# Implementation plan (slim)

Optional background on **how the build was sequenced**. This page is not a rebuild guide.

| Need | Go here |
|------|---------|
| Why a choice was made | [ADRs](../adr/0001-digest-only-gitops.md) |
| What the system is | [architecture](../architecture.md) · [security](../security.md) |
| How to rebuild | [setup 01–14](setup/README.md) |
| How to promote | [deployment](deployment.md) |

## Goal

Deliver a **closed reference architecture** for Online Boutique on one EKS cluster where:

- **Git** is the only place that decides what runs ([ADR-0001](../adr/0001-digest-only-gitops.md)).
- CI builds or retags images, scans, signs, and opens **dev** digest MRs—without talking to the cluster.
- People promote digests `dev → stage → prod`, and prod requires a **manual** Argo CD sync.
- After proof, **teardown** stops AWS cost ([setup 14](setup/14-teardown.md)).

## Done means

For the closed reference run, “done” meant:

1. Foundation up (VPC, EKS, ECR, DNS/TLS path).
2. Argo CD syncs platform tools, then Boutique apps by digest.
3. Digest → promote → prod manual sync (plus frontend canary where enabled) works end to end.
4. Ordered teardown leaves no orphan billable stack.

Proof screenshots (dev storefront, CI, Argo CD): [README — Proof](../../README.md#proof). Stage/prod sync, canary, and rollback crops were not kept there.

## Phase map → setup topics

This is the build order used for the reference. Use the setup topics for CLI steps—not this page.

| Phase | What it delivered | Setup topics | Key ADRs |
|------:|-------------------|--------------|----------|
| 1 | Repo, docs spine, prerequisites | [01](setup/01-prerequisites.md) · [02](setup/02-repo-foundation.md) | [0001](../adr/0001-digest-only-gitops.md) · [0002](../adr/0002-single-cluster-namespaces.md) |
| 2 | Terraform: network, EKS, ECR, OIDC | [03](setup/03-remote-state.md) · [04](setup/04-network-eks-ecr-iam.md) | — |
| 3 | Ingress, DNS, ACM + ALB | [05](setup/05-ingress-dns-tls.md) | [0003](../adr/0003-tls-acm-alb.md) · [0004](../adr/0004-dns-hostname-scheme.md) |
| 4 | Argo CD app-of-apps | [06](setup/06-argocd-bootstrap.md) | [0008](../adr/0008-argocd-appprojects-sso.md) |
| 5 | Kyverno, External Secrets, NetworkPolicy | [07](setup/07-security-baseline.md) | [0007](../adr/0007-admission-verify-and-sbom.md) |
| 6 | Prometheus, Loki, Grafana, Alertmanager | [08](setup/08-observability.md) | [0005](../adr/0005-observability-on-cluster.md) |
| 7 | Boutique Helm + env digest pins | [09](setup/09-boutique-charts.md) | — |
| 8 | GitLab CI: scan, sign, digests | [10](setup/10-gitlab-ci-digest.md) | [0006](../adr/0006-cosign-signing-mode.md) |
| 9 | Promote + frontend canary | [11](setup/11-promotion.md) · [12](setup/12-canary-rollouts.md) | [0009](../adr/0009-canary-analysis-templates.md) |
| 10 | Readiness pass | [13](setup/13-production-readiness.md) | — |
| 11 | Teardown | [14](setup/14-teardown.md) | — |

Phases **1–11** were executed for the closed reference. Topics **15–19** (enforce verify/SBOM, extra CI gates, Argo SSO examples, analysis extras, WAF/Falco) stayed **scaffolds** in Git—not restored under setup 01–14. See [ADR-0007](../adr/0007-admission-verify-and-sbom.md), [0008](../adr/0008-argocd-appprojects-sso.md), [0010](../adr/0010-edge-waf-and-falco.md).

## Milestones (historical)

| Milestone | After phase | Signal |
|-----------|-------------|--------|
| Cluster reachable | 3 | Nodes Ready; HTTPS smoke on boutique DNS |
| Platform complete | 6 | Argo + policy + monitoring in place |
| Production path proven | 10 | Digest promote + prod manual sync path documented |
| Clean teardown | 11 | Destroy ordered; billables gone |

## Scope reminder

**In:** one account, one region, one cluster, three namespaces, digest-only GitOps, short paid window then teardown.

**Out:** multi-cluster HA, 24×7 ops, live demo today, Enforce for signature/SBOM until proven after rebuild.

More: [architecture — out of scope](../architecture.md#out-of-scope) · [security — not claimed](../security.md#what-is-intentionally-not-claimed).

## How to read this repo

1. Skim [README](../../README.md) → [architecture](../architecture.md) → [security](../security.md).
2. Open ADRs for decisions you care about.
3. Rebuild with [setup](setup/README.md); promote with [deployment](deployment.md).
4. Use this page only if you want the **phase story** behind that order.
