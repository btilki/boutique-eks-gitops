# Architecture

## Context and goals

This repository demonstrates **digest-only GitOps** for [Online Boutique](https://github.com/GoogleCloudPlatform/microservices-demo) on Amazon EKS.

A **digest** pins an image by content hash (`sha256:…`) instead of a moving tag such as `:latest`, so the exact artifact under review is the one that can run.

The main rule ([ADR-0001](adr/0001-digest-only-gitops.md)) is that **Git is the only place that decides what runs.** CI must not apply manifests or sync production on its own.

This is a **closed reference architecture** that uses production-oriented GitOps and security patterns. Terraform provisions the AWS foundation, `gitops/` holds what Argo CD should install, and `charts/` contain the application Helm charts. `.gitlab-ci.yml` can lint, build or retag images, scan, sign, and open digest merge requests. After the demonstration, paid AWS resources were deleted, so what remains here is the design in Git rather than a live cluster.

## Functional requirements

Setup guides cite **FR-xx** IDs for traceability. ADRs remain the authoritative decisions; this table maps requirements to topics.

| ID | Requirement | Setup topic | Related |
|----|-------------|-------------|---------|
| FR-01 | Remote Terraform state (S3 + DynamoDB lock) | [03](guides/setup/03-remote-state.md) | — |
| FR-02 | One EKS cluster; `dev` / `stage` / `prod` namespaces | [04](guides/setup/04-network-eks-ecr-iam.md) | [ADR-0002](adr/0002-single-cluster-namespaces.md) |
| FR-03 | Prod workload sync manual; CODEOWNERS on prod Git paths | [06](guides/setup/06-argocd-bootstrap.md), [11](guides/setup/11-promotion.md) | [ADR-0001](adr/0001-digest-only-gitops.md) |
| FR-04 | Public HTTPS via ACM, ALB, Route53 / external-dns | [05](guides/setup/05-ingress-dns-tls.md) | [ADR-0003](adr/0003-tls-acm-alb.md), [0004](adr/0004-dns-hostname-scheme.md) |
| FR-05 | On-cluster metrics, logs, dashboards; alert path proven | [08](guides/setup/08-observability.md) | [ADR-0005](adr/0005-observability-on-cluster.md) |
| FR-06 | Kyverno digest/ECR enforce; ESO; NetworkPolicy baseline | [07](guides/setup/07-security-baseline.md) | [ADR-0007](adr/0007-admission-verify-and-sbom.md) (verify policies Audit) |
| FR-07 | CI scan/sign images; dev-only digest MRs; no cluster deploy | [10](guides/setup/10-gitlab-ci-digest.md) | [ADR-0001](adr/0001-digest-only-gitops.md), [0006](adr/0006-cosign-signing-mode.md) |
| FR-08 | Human digest promotion `dev → stage → prod` | [11](guides/setup/11-promotion.md) | [deployment](guides/deployment.md) |
| FR-09 | Frontend canary on `stage` and `prod` (Rollouts + ALB weights) | [12](guides/setup/12-canary-rollouts.md) | [ADR-0009](adr/0009-canary-analysis-templates.md) |
| FR-10 | Production path evidence, runbooks, M3 sign-off | [13](guides/setup/13-production-readiness.md) | [operations](operations.md) |
| FR-11 | Ordered teardown; no orphan billables | [14](guides/setup/14-teardown.md) | [implementation plan](guides/implementation-plan.md) phase 11 |

## Pin matrix

Versions below are the rebuild targets. CI tool pins live in [`.gitlab-ci.yml`](../.gitlab-ci.yml); Terraform provider pins in [`terraform/envs/prod/versions.tf`](../terraform/envs/prod/versions.tf). Platform Helm chart versions are pinned in [`gitops/apps/platform-apps/applicationset.yaml`](../gitops/apps/platform-apps/applicationset.yaml).

| Component | Pin | Where to verify |
|-----------|-----|-----------------|
| AWS region | `eu-central-1` | `variables.tf`, `.gitlab-ci.yml` |
| Terraform | ≥ 1.9 | `versions.tf`, Topic [01](guides/setup/01-prerequisites.md) |
| AWS provider | ~> 5.80 | `versions.tf` |
| EKS | 1.31 | `terraform/modules/eks/`, Topic 04 |
| Nodes | `m6i.large`, desired 3 (min 2 / max 5) | `terraform.tfvars.example` |
| kubectl | 1.31.x | Topic 01 |
| Helm CLI | 3.16.x | Topic 01; CI `helm_lint` uses 3.16.3 |
| AWS CLI | 2.x | Topic 01 |
| Trivy | 0.71.0 | `.gitlab-ci.yml` |
| cosign | 2.4.3 | `.gitlab-ci.yml` |
| gitleaks | 8.21.2 | `.gitlab-ci.yml` |
| checkov | 3.2.334 | `.gitlab-ci.yml` |
| Kyverno CLI | 1.13.4 | `.gitlab-ci.yml` (offline policy tests) |
| Kyverno (cluster) | chart 3.3.7 | `applicationset.yaml`, Topic 07 |
| External Secrets | chart 0.14.4 | `applicationset.yaml`, Topic 07 |
| Argo Rollouts | chart 2.39.5 | `applicationset.yaml`, Topic 12 |

## System overview

Three parts work together:

| Part | In the repo | Job |
|------|-------------|-----|
| Foundation | `terraform/` | VPC, EKS, ECR, DNS/ACM data, GitLab OIDC role for ECR push |
| Control | `gitops/` | Argo CD install, ApplicationSets, platform tools, env values |
| Workloads | `charts/` + `gitops/envs/` | Helm charts; per-env values with **digest** pins |

`dev`, `stage`, and `prod` are **namespaces on one cluster** ([ADR-0002](adr/0002-single-cluster-namespaces.md)). Public HTTPS ends at an ALB with an ACM certificate ([ADR-0003](adr/0003-tls-acm-alb.md)). Hostnames follow [ADR-0004](adr/0004-dns-hostname-scheme.md).

### Component diagram

How the pieces fit (from the closed reference config in Git).

```mermaid
graph TB
  subgraph Internet
    U[Users]
    GL[GitLab CI]
    GitRepo[(Git repository)]
  end

  subgraph AWS["AWS eu-central-1"]
    R53[Route53]
    ACM[ACM certs]
    ECR[ECR repos Boutique + redis]
    SM[Secrets Manager / SSM]
    TFSTATE[(S3 + DynamoDB state)]

    subgraph VPC["VPC multi-AZ"]
      ALB[Application Load Balancer]
      NAT[NAT Gateway single]

      subgraph EKS["EKS 1.31 — m6i.large node group"]
        subgraph plat_ns["platform / argocd / monitoring"]
          LBC[AWS LB Controller]
          EDNS[external-dns]
          CM[cert-manager]
          ARGO[Argo CD]
          KY[Kyverno]
          ESO[External Secrets]
          RO[Argo Rollouts]
          PROM[Prometheus]
          LOKI[Loki]
          GRAF[Grafana]
          AM[Alertmanager]
        end

        subgraph apps["dev / stage / prod"]
          FE[frontend Rollout]
          SVC[catalog cart checkout currency payment shipping]
          REDIS[(Redis)]
        end
      end
    end
  end

  U -->|HTTPS| ALB
  ALB --> FE
  ALB --> ARGO
  ALB --> GRAF
  GL -->|OIDC| ECR
  GL -->|dev digest MR| GitRepo
  ARGO -->|git pull| GitRepo
  ARGO --> LBC & EDNS & CM & KY & ESO & RO & PROM & LOKI & GRAF & AM
  ARGO --> FE & SVC & REDIS
  LBC --> ALB
  EDNS --> R53
  ACM -.-> ALB
  ESO --> SM
  FE & SVC -->|digest pull| ECR
  AM -->|email| Internet
  TFSTATE -.-> VPC
```

Users and GitLab CI sit outside AWS. CI opens **dev** digest merge requests into the Git repository, and Argo CD pulls from that same repo. Inside the VPC, an ALB sits in front of EKS. Platform tools (Argo CD, policy, ingress helpers, and monitoring) share the cluster with the Boutique workloads. ECR stores images by digest, Secrets Manager feeds External Secrets, and Terraform state lives in S3 with a DynamoDB lock. A single NAT gateway handles egress as a deliberate cost trade-off.

## Components

### Terraform (`terraform/`)

Start here: **`terraform/envs/prod/`**. It wires the modules for the example region (`eu-central-1`).

| Module | Role |
|--------|------|
| `network` | VPC, public/private subnets, one NAT, endpoints for S3/ECR |
| `eks` | EKS control plane + managed node group |
| `ecr` | Eight repos: seven Boutique services (including `frontend`) plus `redis` (`terraform/envs/prod/main.tf`) |
| `dns` | Route53 zone data + ACM cert for boutique hosts |
| `iam_gitlab_oidc` | GitLab OIDC + CI role that can **push to ECR only** (not cluster admin) |
| `irsa` | Helper for IAM roles tied to Kubernetes service accounts |

Remote state uses the pattern in `backend.hcl.example`. Real `backend.hcl` and `terraform.tfvars` stay on your machine (gitignored). Optional `terraform/modules/waf/` supports edge WAF ([ADR-0010](adr/0010-edge-waf-and-falco.md)).

### GitOps (`gitops/`)

Argo CD reads this tree. People and CI change Git; Argo applies the result.

| Area | Path | What it deploys |
|------|------|-----------------|
| Bootstrap | `gitops/bootstrap/argocd/`, `gitops/bootstrap/root/` | Argo CD values; **root** app points at `gitops/apps` |
| App-of-apps | `gitops/apps/` | ApplicationSets for platform and workloads |
| Platform | `gitops/platform/` | LB controller, external-dns, cert-manager, Kyverno, External Secrets, NetworkPolicies, monitoring, Argo Rollouts, optional Falco |
| Environments | `gitops/envs/{dev,stage,prod}/` | Namespaces and per-service values (digests, hosts, canary flags) |

**AppProjects** (`boutique-platform`, `boutique-workloads`) and sync **waves** (install order) are in `gitops/apps/README.md`. Platform tools install first; then policies; then rollouts and monitoring; then namespaces (wave 35) and Boutique apps (wave 40).

The workload ApplicationSet (`gitops/apps/workload-apps/boutique-applicationset.yaml`) makes one Argo app per `(service × env)` for eight services: seven Boutique charts (including `frontend`) plus `redis`. Charts live in `charts/<service>`. Env pins live in `gitops/envs/<env>/values/<service>.yaml`.

### Charts (`charts/`)

Seven microservice charts plus **`redis`**. Templates use `image.repository` and `image.digest` (see `charts/frontend/templates/rollout.yaml`—`@{{ .Values.image.digest }}`, not a floating tag).

`frontend` can be a normal Deployment (usual in `dev`) or an Argo **Rollout** when `canary.enabled` is true (`stage` / `prod` values). Canary analysis templates live under `gitops/platform/argo-rollouts/analysis/` ([ADR-0009](adr/0009-canary-analysis-templates.md)).

## Runtime and data flow

**Build the cloud once (rebuild):** Run Terraform for networking, the cluster, registries, and DNS/TLS basics. Cluster administration stays with operators. The GitLab OIDC role is **ECR-only**, so CI cannot become a second deploy path ([ADR-0001](adr/0001-digest-only-gitops.md)).

**Publish images:** When reference CI is enabled (GitLab CI/CD variables `ENABLE_REFERENCE_CI` and/or `ENABLE_REPO_GATES` set to `true`), jobs lint, run policy tests, publish into ECR, scan with Trivy, sign with cosign ([ADR-0006](adr/0006-cosign-signing-mode.md)), attach SBOM data when configured ([ADR-0007](adr/0007-admission-verify-and-sbom.md)), and open a digest MR under `gitops/envs/dev/`. By default the pipeline retags the `:bootstrap` image into ECR (`BOUTIQUE_BUILD_MODE=ecr-bootstrap`); `BOUTIQUE_BUILD_MODE=git` is an alternative that rebuilds from GitHub.

**Apply from Git:** After merge, Argo CD syncs platform components first (waves 5–31), then namespaces and Boutique apps. Kyverno policies in `gitops/platform/kyverno/policies/` require digest-shaped images and allowed ECR registries. Signature and SBOM verify policies remain Audit only; see [security](security.md#admission-and-runtime).

**Serve traffic:** Ingress settings in env values drive AWS Load Balancer Controller to an ALB with ACM. external-dns updates Route53, and NetworkPolicies in `gitops/platform/network-policies/` limit traffic between namespaces.

**Watch the system:** Prometheus, Loki, and Grafana live under `gitops/platform/monitoring/` ([ADR-0005](adr/0005-observability-on-cluster.md)). In this reference, Alertmanager delivered email rather than a paid paging product.

### GitOps and CI sequence

How a change becomes a pinned digest on the cluster. CI never runs `kubectl` or `argocd sync`.

```mermaid
sequenceDiagram
  participant Dev as Engineer
  participant GL as GitLab CI
  participant ECR as ECR
  participant Git as Git repo
  participant Argo as Argo CD
  participant K8s as EKS

  Dev->>GL: push / MR merge to app path
  GL->>GL: test → publish (retag :bootstrap, or build if mode=git)
  GL->>ECR: OIDC push digest
  GL->>GL: Trivy CRITICAL gate
  GL->>GL: cosign sign (by digest already in ECR)
  GL->>Git: open dev digest MR (dev values files only)
  Dev->>Git: merge digest MR
  Argo->>Git: poll/webhook
  Argo->>K8s: sync auto for dev/stage, manual for prod
  K8s->>ECR: pull by digest
```

CI publishes a digest to ECR (default: retag `:bootstrap`), scans and signs that digest, then opens an MR that only touches `gitops/envs/dev/values/*.yaml`. After merge, Argo CD syncs the cluster and pods pull by digest.

Day-2 operations: [operations](operations.md). IAM, signing, and admission: [security](security.md).

## Environments and promotion

| Namespace | Argo auto-sync | Typical use |
|-----------|----------------|-------------|
| `dev` | Yes (`autoSync: true`) | First place for digest MRs |
| `stage` | Yes | Next promote; frontend canary |
| `prod` | **No** (`autoSync: false`) | Sync by hand in Argo CD |

Promotion is **digest-only**: merge requests change pins in `gitops/envs/<env>/values/*.yaml`, and CI never calls the cluster API. The order is `dev → stage → prod`. CI opens the **dev** digest MR only; people open stage and prod promote MRs by hand with the same digest pins (see [guides/deployment.md](guides/deployment.md)). Prod paths appear in `CODEOWNERS`, but GitLab Code owner approval must be enabled for that file to enforce reviews.

Manual prod sync is intentional: the production apply appears in Argo history, and merging to Git is not the same as going live in prod.

### Deployment flowchart

From pipeline to prod, and rollback with Git.

```mermaid
flowchart TD
  A[git push] --> B[GitLab CI test/build]
  B --> C{Trivy CRITICAL pass?}
  C -->|no| X[Fail pipeline]
  C -->|yes| D[cosign sign + ECR push]
  D --> E[Open digest MR to envs/dev]
  E --> F[Human merge]
  F --> G[Argo syncs dev]
  G --> H[Human promote MR to stage]
  H --> I[Argo syncs stage + canary]
  I --> J[Human promote MR to prod]
  J --> K[Owner approves if GitLab code-owner setting is on]
  K --> L[Manual Argo sync prod]
  L --> M[Prod Rollout when canary.enabled]
  M --> N{Bad release?}
  N -->|yes| O[git revert]
  O --> G
  N -->|no| P[Done]
```

Default-branch CI opens a **dev** digest MR after Trivy and cosign succeed. People promote digests to stage and prod with their own merge requests. Production still needs a **manual** Argo CD sync, and CODEOWNERS enforcement depends on GitLab project settings. A bad release is rolled back with `git revert`, after which Argo CD applies the previous digest again.

## Key trade-offs

| Choice | Upside | Downside |
|--------|--------|----------|
| One cluster, three namespaces ([ADR-0002](adr/0002-single-cluster-namespaces.md)) | Lower cost for a short reference | Weaker isolation than separate clusters or accounts |
| One NAT gateway | Cheaper egress | If that AZ egress fails, outbound traffic suffers |
| Metrics/logs on the cluster ([ADR-0005](adr/0005-observability-on-cluster.md)) | Dashboards live in Git | You run retention, size, and alert routing yourself |
| Digest-only + Kyverno | Strong “what image is this?” story | You need real digests in ECR before the loop works |
| Manual prod sync | Clear prod gate | Slower than full auto-promote |

AppProjects and deferred SSO/notifications: [ADR-0008](adr/0008-argocd-appprojects-sso.md). Optional WAF/Falco scaffold: [ADR-0010](adr/0010-edge-waf-and-falco.md).

## Related ADRs

Decisions this page does not repeat:

| ADR | Topic |
|-----|--------|
| [0001](adr/0001-digest-only-gitops.md) | Git-only deploy; CI limits |
| [0002](adr/0002-single-cluster-namespaces.md) | One cluster; env namespaces |
| [0003](adr/0003-tls-acm-alb.md) | ACM on ALB |
| [0004](adr/0004-dns-hostname-scheme.md) | Hostnames and zones |
| [0005](adr/0005-observability-on-cluster.md) | Prometheus / Loki / Grafana on cluster |
| [0006](adr/0006-cosign-signing-mode.md) | Cosign signing in CI |
| [0007](adr/0007-admission-verify-and-sbom.md) | Kyverno verify policies |
| [0008](adr/0008-argocd-appprojects-sso.md) | Argo CD projects / SSO stance |
| [0009](adr/0009-canary-analysis-templates.md) | Frontend canary analysis |
| [0010](adr/0010-edge-waf-and-falco.md) | Optional WAF and Falco |

## Out of scope

This file does not replace the module READMEs under `terraform/`, `gitops/`, or `charts/`. Those remain the detailed file maps.

It also does not promise multi-region disaster recovery, around-the-clock operations, or a live public service. The reference cluster was deleted after the milestones.

Rebuild: [guides/getting-started.md](guides/getting-started.md) and [guides/setup/](guides/setup/README.md) (topics 01–14). Optional phase map: [guides/implementation-plan.md](guides/implementation-plan.md). Promotion: [guides/deployment.md](guides/deployment.md). Security claims and non-goals: [security.md](security.md).
