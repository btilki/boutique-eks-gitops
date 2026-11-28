# Setup guide (topics 01–14)

Step-by-step rebuild path for the **closed reference architecture**. Follow topics in order. There is no live AWS stack from the last run—these guides are for executing a new provision + teardown cycle.

Portfolio context: [getting started](../getting-started.md) · [implementation plan](../implementation-plan.md) · [architecture](../../architecture.md) · [operations](../../operations.md) · [security](../../security.md)

**Authority:** For CLI/order of operations during bootstrap, this directory wins over short guide stubs. Module READMEs under `terraform/` and `gitops/` remain the file-level map.

Topics **15–19** (supply-chain enforce, extra CI gates, Argo hardening, analysis templates, WAF/Falco) were **scaffolds only** and are **not** restored here.

## Topic sequence

| # | Topic | Guide |
|---|--------|-------|
| 01 | Prerequisites | [01-prerequisites.md](01-prerequisites.md) |
| 02 | Repo foundation | [02-repo-foundation.md](02-repo-foundation.md) |
| 03 | Terraform remote state | [03-remote-state.md](03-remote-state.md) |
| 04 | Network, EKS, ECR, IAM | [04-network-eks-ecr-iam.md](04-network-eks-ecr-iam.md) |
| 05 | Ingress, DNS, TLS | [05-ingress-dns-tls.md](05-ingress-dns-tls.md) |
| 06 | Argo CD bootstrap | [06-argocd-bootstrap.md](06-argocd-bootstrap.md) |
| 07 | Security baseline | [07-security-baseline.md](07-security-baseline.md) |
| 08 | Observability | [08-observability.md](08-observability.md) |
| 09 | Boutique charts | [09-boutique-charts.md](09-boutique-charts.md) |
| 10 | GitLab CI digests | [10-gitlab-ci-digest.md](10-gitlab-ci-digest.md) |
| 11 | Promotion | [11-promotion.md](11-promotion.md) |
| 12 | Canary rollouts | [12-canary-rollouts.md](12-canary-rollouts.md) |
| 13 | Production reference checklist | [13-production-readiness.md](13-production-readiness.md) |
| 14 | Teardown | [14-teardown.md](14-teardown.md) |

Dependency: complete 01 → 14 in order. Topic 10 also needs GitLab OIDC from topic 04. Topic 14 may run early on abort—still use ordered destroy ([runbook](../../runbooks/teardown.md)).

## Conventions (short)

| Item | Value |
|------|--------|
| Region | `eu-central-1` |
| Envs | `dev` / `stage` / `prod` namespaces on one EKS cluster |
| Hard rule | **CI never deploys** — digest MRs only ([ADR-0001](../../adr/0001-digest-only-gitops.md)) |
| After tests | Topic 14 teardown to stop billables |

Screenshots from the reference run live under [`assets/images/setup/`](../../../assets/images/setup/). Pins and gates live in [`.gitlab-ci.yml`](../../../.gitlab-ci.yml), ADRs, and this topic sequence. Prefer [architecture](../../architecture.md) and [operations](../../operations.md) over any legacy doc names in older notes.