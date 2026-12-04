# Security

How to read this page:

- **In the repo** — you can open a file and verify the claim directly.
- **Design intent** — this is what the design aims for, but it may still need a rebuild setting, a GitLab admin toggle, or a policy change from `Audit` to `Enforce`.

Related: [architecture](architecture.md). Decisions: [ADR-0001](adr/0001-digest-only-gitops.md) (CI does not deploy), [0006](adr/0006-cosign-signing-mode.md), [0007](adr/0007-admission-verify-and-sbom.md), [0003](adr/0003-tls-acm-alb.md), [0008](adr/0008-argocd-appprojects-sso.md), [0010](adr/0010-edge-waf-and-falco.md).

## Threat posture

**Design intent:** A low-cost **closed reference architecture** that uses production-oriented GitOps and security patterns in a single AWS account. It is not a multi-tenant SaaS and not a regulated production estate. The cluster was deleted after the milestones, so today the repository is proof and reusable configuration rather than a live target.

**In the repo:** Pipelines stay **off** unless GitLab CI/CD variables `ENABLE_REFERENCE_CI` or `ENABLE_REPO_GATES` are set to `true` (workflow rules in `.gitlab-ci.yml`). That avoids noisy failures after teardown when OIDC and ECR are gone.

**Design intent:** People with cloud admin rights remain trusted. The focus is **who may deploy** and **how images enter Git**, not a full zero-trust model against every insider.

## Identity and access

### In the repo

| Control | Where |
|---------|--------|
| GitLab CI → AWS **ECR only** (no EKS / Kubernetes API in the IAM policy) | `terraform/modules/iam_gitlab_oidc/` |
| CI must **not** use `kubectl` or `argocd`; no long-lived AWS keys; `gitops_digest_mr` checks this | `.gitlab-ci.yml` |
| Digest MRs may change **`gitops/envs/dev/values/*.yaml` only**; any other path fails the job | `.gitlab-ci.yml` (`gitops_digest_mr`) |
| Argo CD **AppProjects** limit workload apps to `dev` / `stage` / `prod` and allowed resource kinds | `gitops/bootstrap/argocd/hardening/projects/` |
| Prod env paths listed in **`CODEOWNERS`** | `CODEOWNERS` (`/gitops/envs/prod/**`) |
| Prod Argo apps: **manual sync** (`autoSync: false`) | `gitops/apps/workload-apps/boutique-applicationset.yaml` |

### Design intent

- Turn on GitLab **Code owner approval** on the default branch, or `CODEOWNERS` is only documentation (see comments in `CODEOWNERS`).
- Argo CD SSO / Dex and notification files under `gitops/bootstrap/argocd/hardening/` are **examples only** ([ADR-0008](adr/0008-argocd-appprojects-sso.md)).
- On a real rebuild, tighten GitLab OIDC `gitlab_ref_pattern` to protected branches (TODO in `terraform/modules/iam_gitlab_oidc`).
- Operators still run Terraform and hold EKS admin for bootstrap. That split is intentional and sits outside the CI role: CI can push to ECR and open **dev** digest MRs, but it cannot administer the cluster.

## Supply chain

### In the repo

**Registry and pins**

- ECR repos: **immutable tags**, scan-on-push — `terraform/modules/ecr/main.tf`.
- Charts and Rollouts use `repository@digest` — e.g. `charts/frontend/templates/rollout.yaml`.
- Kyverno **`require-image-digest`** and **`deny-latest-tag`**: `Enforce` — `gitops/platform/kyverno/policies/`.
- **`ecr-registry-allowlist`**: `Enforce` in Boutique namespaces (exception label for canary analysis jobs).

ECR tag immutability protects registry tags; digest pinning and Kyverno admission policies independently control which image references workloads may use.

**CI (when GitLab CI/CD variable `ENABLE_REFERENCE_CI` is `true` on the default branch)**

| Stage | What it does |
|-------|----------------|
| `test` | `helm_lint`, **gitleaks** (`.gitleaks.toml`), **checkov** on `terraform/` (`.checkov.yaml`), **Kyverno CLI** tests — `tests/policy/unit/` |
| `build` / `scan` | Build or retag to ECR; **Trivy** fails on unfixed **CRITICAL** findings |
| `sign` / `sbom` | **cosign** keyless sign (`SIGSTORE_ID_TOKEN`); CycloneDX SBOM + `cosign attest` |
| `gitops` | Opens an MR that updates **dev** digests only |

**Local:** `.pre-commit-config.yaml` runs gitleaks, private-key checks, and Terraform fmt/validate.

### Design intent

- Promote to **stage/prod** with human MRs—not CI writing those paths. See [guides/deployment.md](guides/deployment.md).
- Kyverno **`verify-image-signatures`** and **`verify-sbom-attestation`** ship as **`Audit`**. Switch to `Enforce` only after signed images work in-cluster ([ADR-0007](adr/0007-admission-verify-and-sbom.md)).
- Checkov reports findings; `.checkov.yaml` baselining is ongoing hygiene, not a formal certificate.

## Admission and runtime

### In the repo

- Five Kyverno ClusterPolicies under `gitops/platform/kyverno/policies/` (digest, deny-latest, ECR allowlist, verify signature, verify SBOM), synced at wave 21.
- Digest and registry policies are enforced; signature and SBOM verification policies currently report violations in Audit mode rather than blocking admission.
- Argo Rollouts + AnalysisTemplates for frontend canaries — `gitops/platform/argo-rollouts/analysis/` ([ADR-0009](adr/0009-canary-analysis-templates.md)).
- Offline policy tests for admit/deny — `tests/policy/unit/kyverno-test.yaml`.

### Design intent

- Falco values exist (`gitops/platform/falco/values.yaml`) but Falco is **not** in ApplicationSets by default. Enable with `falco-applicationset-snippet.yaml.example` ([ADR-0010](adr/0010-edge-waf-and-falco.md)).
- Runtime signals are aimed at stdout / Loki—not a full SOC product.
- Canary analysis helps safe promotes. It is not a pen-test or threat-hunting program.

## Secrets

### In the repo

- External Secrets Operator + ClusterSecretStore for AWS Secrets Manager and SSM (IRSA on `external-secrets/external-secrets`) — `gitops/platform/external-secrets/clustersecretstore.yaml`.
- Example: SMTP secret for Alertmanager — `gitops/platform/monitoring/manifests/externalsecret-smtp.yaml`.
- Sample for authors — `examples/externalsecret-sample.yaml`.
- Rule in `gitops/README.md`: **no raw secrets** in `gitops/`—references only.

### Design intent

- App and operator secrets live in **AWS Secrets Manager / SSM**. Terraform uses gitignored `terraform.tfvars` and `backend.hcl` (`terraform/README.md`).
- CI uses short-lived `CI_JOB_TOKEN` for Git push—not long-lived cluster deploy keys ([ADR-0001](adr/0001-digest-only-gitops.md)).

## Network and edge

### In the repo

| Layer | Evidence |
|-------|----------|
| **TLS** | ACM in `terraform/modules/dns/`; public ingress via AWS Load Balancer Controller — `gitops/platform/aws-load-balancer-controller/` ([ADR-0003](adr/0003-tls-acm-alb.md)) |
| **DNS** | external-dns — `gitops/platform/external-dns/` |
| **Pod-to-pod** | NetworkPolicy baselines per env (default-deny, DNS, same namespace, ALB from VPC) — `gitops/platform/network-policies/{dev,stage,prod}.yaml` |
| **Egress shape** | Private subnets + one NAT — `terraform/modules/network/` (cost trade-off; not a full security wall by itself) |

### Design intent

- **WAF:** `terraform/modules/waf/` + `examples/waf-ingress-annotation.example.yaml` — optional ([ADR-0010](adr/0010-edge-waf-and-falco.md)); not required for the closed reference.
- **cert-manager** is installed for in-cluster TLS patterns. Public boutique hosts in the reference used **ACM on ALB**, not public certs from cert-manager ([ADR-0003](adr/0003-tls-acm-alb.md)).
- Hostnames: [ADR-0004](adr/0004-dns-hostname-scheme.md).

## What is intentionally not claimed

This repo does **not** include:

- A root **`SECURITY.md`** with a public vulnerability contact process.
- SOC 2, ISO, formal pen-test results, or ongoing red-team work.
- Any claim that signature or SBOM verification was enforced at admission; those policies ship as **`Audit`**.
- Guaranteed **CODEOWNERS** enforcement without GitLab project settings.
- A live, watched production edge (the reference was **torn down**).
- CI AWS OIDC **not** limited to protected branches yet (`gitlab_ref_pattern` defaults to `*`; tighten in `terraform/modules/iam_gitlab_oidc` on rebuild).

Scope and quiet CI: [README](../README.md) and [architecture — out of scope](architecture.md#out-of-scope).
