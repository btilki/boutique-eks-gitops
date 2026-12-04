# Getting started

This page is the short path to **rebuild** the platform. The last reference run was **torn down**, so you create AWS resources again. For the system map, see [architecture](../architecture.md).

**Full steps:** follow [`docs/guides/setup/`](setup/README.md) topics **01 → 14**. That sequence is what the closed reference used. This page stays an overview; the setup topics hold the CLI detail.

Optional background on why the work was ordered that way: [implementation plan](implementation-plan.md) (phase map only—not a rebuild guide).

## Prerequisites

| Need | Notes |
|------|--------|
| AWS account | Default region: `eu-central-1` |
| CLI tools | Terraform ≥ 1.9, `kubectl`, `helm`, `aws` |
| GitLab project | For CI: set GitLab CI/CD variable `ENABLE_REFERENCE_CI=true` when AWS and OIDC exist (workflow in `.gitlab-ci.yml`) |
| Local checks | Root [`Makefile`](../../Makefile) — `make help`, `make lint`, `make docs-check` (no apply, no deploy) |

Optional: `kyverno test tests/policy/unit` — [`tests/policy/unit/README.md`](../../tests/policy/unit/README.md).

## Bootstrap order

Use the setup topic list (summary):

1. [01 Prerequisites](setup/01-prerequisites.md)
2. [02 Repo foundation](setup/02-repo-foundation.md)
3. [03 Remote state](setup/03-remote-state.md)
4. [04 Network / EKS / ECR / IAM](setup/04-network-eks-ecr-iam.md)
5. [05 Ingress / DNS / TLS](setup/05-ingress-dns-tls.md)
6. [06 Argo CD bootstrap](setup/06-argocd-bootstrap.md)
7. [07 Security baseline](setup/07-security-baseline.md)
8. [08 Observability](setup/08-observability.md)
9. [09 Boutique charts](setup/09-boutique-charts.md)
10. [10 GitLab CI digests](setup/10-gitlab-ci-digest.md)
11. [11 Promotion](setup/11-promotion.md)
12. [12 Canary](setup/12-canary-rollouts.md)
13. [13 Readiness](setup/13-production-readiness.md)
14. [14 Teardown](setup/14-teardown.md)

Index: [setup/README.md](setup/README.md). Install order (waves): `gitops/apps/README.md`. Main rule: [ADR-0001](../adr/0001-digest-only-gitops.md).

## Verify

| Check | Where |
|-------|--------|
| Topic gates | Exit checks inside each setup topic |
| Argo health | Apps in `argocd`; workloads named `*-dev` / `*-stage` / `*-prod` |
| Digests | `gitops/envs/<env>/values/*.yaml` |
| Ingress | [`examples/smoke-ingress.yaml`](../../examples/smoke-ingress.yaml); [ADR-0004](../adr/0004-dns-hostname-scheme.md) |

Next: [deployment](deployment.md). Phase story: [implementation plan](implementation-plan.md). Day-2: [operations](../operations.md).
