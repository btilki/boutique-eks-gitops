# GitOps apps — ApplicationSets and sync rules

**Setup:** Topic 06 · **ADR:** [0001](../../docs/adr/0001-digest-only-gitops.md) · [0008](../../docs/adr/0008-argocd-appprojects-sso.md)

## Layout

| Path | Role |
|------|------|
| `platform-apps/` | ApplicationSet for shared platform components |
| `workload-apps/` | ApplicationSet for `dev` / `stage` / `prod` namespaces |

Root Application (`gitops/bootstrap/root/application.yaml`) syncs **this directory**.

## AppProjects (ADR-0008)

| Project | Used by |
|---------|---------|
| `default` | Root app, ApplicationSets bootstrap, `argocd-hardening` |
| `boutique-platform` | Platform Helm apps + most platform manifests |
| `boutique-workloads` | Boutique Helm apps + env namespace apps |

Sync **`argocd-hardening`** (AppProjects) before other named-project apps on rebuild.

## Sync waves

| Wave | Content | When |
|------|---------|------|
| 5 | Argo AppProjects (`argocd-hardening`) | ADR-0008 |
| 10 | Ingress stack (LB controller, external-dns, cert-manager) | Topic 05/06 |
| 20 | Kyverno + External Secrets operators | Topic 07 |
| 21 | Policies, ClusterSecretStores, NetworkPolicies | Topic 07 |
| 25 | Argo Rollouts | Topic 12 |
| 26 | Rollouts AnalysisTemplates | ADR-0009 |
| 30 | Observability (kube-prometheus-stack, Loki) | Topic 08 |
| 31 | Monitoring manifests (SMTP ExternalSecret, PrometheusRules) | Topic 08 |
| 35 | Env namespaces | Topic 06/09 |
| 40 | Workloads (Boutique) | Topic 09+ |

ApplicationSets:

- `platform-apps` — Helm operators  
- `platform-manifests` — directory manifests (policies/NP/secret stores)

## Sync policy (locked)

| Env | Automated sync | Notes |
|-----|----------------|-------|
| platform | Yes | Self-heal + prune |
| `dev` | Yes | Digest MRs land here first |
| `stage` | Yes | Promotion + canary later |
| `prod` | **No** — manual sync only | CODEOWNERS `@btilki`; never enable auto-sync |

## REPLACE tokens (fork / rebuild)

Before Argo can sync from your fork, set your **HTTPS GitLab clone URL** everywhere the reference uses `https://gitlab.com/btilki/boutique-eks-gitops.git` (search the repo for that string or `REPLACE`).

| File | What to change |
|------|----------------|
| `gitops/bootstrap/root/application.yaml` | `spec.source.repoURL` |
| `gitops/apps/platform-apps/applicationset.yaml` | `ref: values` source `repoURL` |
| `gitops/apps/platform-apps/applicationset-manifests.yaml` | `spec.template.spec.source.repoURL` |
| `gitops/apps/workload-apps/applicationset.yaml` | namespace apps `repoURL` |
| `gitops/apps/workload-apps/boutique-applicationset.yaml` | chart + values `repoURL` (two sources) |
| `gitops/bootstrap/argocd/hardening/projects/boutique-platform.yaml` | `sourceRepos` entry |
| `gitops/bootstrap/argocd/hardening/projects/boutique-workloads.yaml` | `sourceRepos` entry |
| `gitops/platform/kyverno/policies/verify-image-signatures.yaml` | `subjectRegExp` (GitLab Fulcio: `…/path//.gitlab-ci.yml@ref` — `//` is intentional) |
| `gitops/platform/kyverno/policies/verify-sbom-attestation.yaml` | same `subjectRegExp` as signatures policy |

Also replace **account-specific** values called out in Topic 05–09: IRSA role ARNs in platform Helm `values.yaml`, ACM certificate ARNs and ECR registry in `gitops/envs/*/values/*.yaml`, and `terraform.tfvars` / `backend.hcl` locally.

Register the same Git URL and credentials in Argo CD ([Topic 06](../../docs/guides/setup/06-argocd-bootstrap.md) Step 6.3). Optional examples (`falco-applicationset-snippet.yaml.example`, Dex/notifications) carry their own `REPLACE` comments.

## Boutique workloads (Topic 09)

| AppSet | Purpose |
|--------|---------|
| `workload-namespaces` | Sync `namespace.yaml` only |
| `boutique-workloads` | Helm apps per service × env (`boutique-applicationset.yaml`) |

Prod service apps: **manual sync** (`autoSync: false`).
