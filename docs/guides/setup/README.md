# Setup guide (topics 01–14)

This directory is the step-by-step rebuild path for the closed reference architecture. Follow topics in order. There is no live AWS stack from the last run; these guides describe how to execute a new provision-and-teardown cycle.

Related: [getting started](../getting-started.md) · [implementation plan](../implementation-plan.md) · [architecture](../../architecture.md) · [operations](../../operations.md) · [security](../../security.md)

**Authority:** During bootstrap, this directory overrides shorter guide stubs for CLI commands and step order. Module READMEs under `terraform/` and `gitops/` remain the file-level map.

Optional scaffolds (SBOM/verify, CI repo gates, AppProjects/SSO examples, analysis templates, WAF/Falco) live in Git and ADRs [0007](../../adr/0007-admission-verify-and-sbom.md)–[0010](../../adr/0010-edge-waf-and-falco.md); they are not separate setup topics in this 01–14 sequence.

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

Complete topics 01 through 14 in order. Topic 10 also depends on GitLab OIDC from Topic 04. If you abort early, you may run Topic 14 before later milestones, but still follow the ordered destroy steps in the [teardown runbook](../../runbooks/teardown.md).

## Conventions (short)

| Item | Value |
|------|--------|
| Region | `eu-central-1` |
| Envs | `dev` / `stage` / `prod` namespaces on one EKS cluster |
| Hard rule | **CI never deploys** — digest MRs only ([ADR-0001](../../adr/0001-digest-only-gitops.md)) |
| After tests | Topic 14 teardown to stop billables |

Screenshots from the reference run live under [`assets/images/setup/`](../../../assets/images/setup/). Pins: [pin matrix](../../architecture.md#pin-matrix), [`.gitlab-ci.yml`](../../../.gitlab-ci.yml), Terraform/module READMEs, and ApplicationSet chart versions. Gates and ADRs are cited per topic. Prefer [architecture](../../architecture.md) and [operations](../../operations.md) over any legacy doc names in older notes.