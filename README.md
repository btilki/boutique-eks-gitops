# boutique-eks-gitops

[![Terraform](https://img.shields.io/badge/terraform-%3E%3D1.9-purple.svg)](https://www.terraform.io/)
[![EKS](https://img.shields.io/badge/EKS-1.31-FF9900.svg)](https://aws.amazon.com/eks/)
[![GitLab CI](https://img.shields.io/badge/CI-GitLab%20CI-FC6D26.svg)](https://docs.gitlab.com/ee/ci/)
[![Argo CD](https://img.shields.io/badge/GitOps-Argo%20CD-EF7B4D.svg)](https://argo-cd.readthedocs.io/)
[![Maturity](https://img.shields.io/badge/maturity-reference%20(torn%20down)-blue.svg)](docs/architecture.md)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

## What this is

This repo is a platform engineering reference implementation for [Online Boutique](https://github.com/GoogleCloudPlatform/microservices-demo) on Amazon EKS. It includes Terraform, Argo CD, Helm charts, security policy, monitoring, and GitLab CI.

Images are pinned by **digest** (a fixed content hash), not by floating tags like `:latest`. GitLab CI opens merge requests that only change those digests. **Argo CD** applies what is in Git. **CI never deploys** to the cluster. CI does write to Git (it opens a merge request), but it has no cluster access.

This is a **closed reference architecture** using production-oriented GitOps and security patterns: the path was built and tested, then the paid AWS resources were deleted. There is no live cluster to open today.

## Problem it solves

If CI deploys with moving tags, or runs `kubectl` / `argocd` itself, you get two sources of truth: the pipeline and Git. It is hard to answer “what is running?” and hard to review a release.

This project keeps **one** source of truth: Git. CI builds or retags images, scans them, signs them by digest, and opens digest-only merge requests. Kyverno signature and SBOM verification policies are configured in Audit mode. Argo CD syncs the cluster from Git. You can review each promote step and roll back with `git revert`.

## Architecture at a glance

One EKS cluster. Three namespaces: `dev`, `stage`, and `prod`. Prod sync in Argo CD is **manual**. Public HTTPS uses ACM on an ALB. The platform layer includes Kyverno, External Secrets, and NetworkPolicy. Signature and SBOM checks in Kyverno are in Audit mode; digest and registry rules are enforced.

CI opens digest-only merge requests for **dev**; stage and prod promotions are created by humans, and prod requires a separate manual Argo CD sync.

More detail: [architecture](docs/architecture.md). Main decision: [ADR-0001](docs/adr/0001-digest-only-gitops.md).

```mermaid
flowchart LR
  GL[GitLab CI] -->|dev digest MR| Git[(Git)]
  GL -->|OIDC push| ECR[ECR]
  Git -->|pull| Argo[Argo CD]
  Argo --> Dev[dev]
  Argo --> Stage[stage]
  Argo --> Prod[prod]
  Users((Users)) -->|HTTPS ACM+ALB| Dev & Stage & Prod
```

CI opens **dev** digest MRs only. Stage and prod promotions are human-reviewed; prod requires manual Argo CD sync.

## Proof

Screenshots from the reference run (2026-07-19). The stack was deleted after that—these are history, not a live demo. More images: `assets/images/setup/`. Not shown here: stage/prod sync, canary run, or rollback—those paths exist in Git but were not captured in these crops.

**Argo CD** — apps Healthy on `argocd.boutique.biroltilki.art` (a few were OutOfSync in this crop; expected for prod apps until a manual sync):

![Argo CD applications dashboard](assets/images/setup/06-argocd-applications-dashboard.png)

**GitLab CI** — pipeline passed: lint → build → scan → sign → `gitops_digest_mr`:

![GitLab CI pipeline passed](assets/images/setup/10-gitlab-ci-pipeline-passed.png)

**Storefront** — `https://dev-boutique.biroltilki.art` over HTTPS. The purple `local` badge is the Boutique demo default when `ENV_PLATFORM` is not set. It does **not** mean a local Docker run:

![Boutique dev homepage](assets/images/setup/09-boutique-dev-homepage.png)

## Tech stack

| Area | Tools used in this repo |
|------|-------------------------|
| Cloud | AWS `eu-central-1` · Terraform ≥ 1.9 · EKS 1.31 |
| Delivery | Argo CD · Argo Rollouts · GitLab CI · ECR · Trivy · cosign |
| Policy / edge | Kyverno · External Secrets · NetworkPolicy · ACM + ALB |
| Monitoring | Prometheus · Loki · Grafana · Alertmanager |

Security notes: [security](docs/security.md). Day-2 ops and runbooks: [operations](docs/operations.md).

## Repo map

![Boutique EKS GitOps Platform — Repository Map and Navigation](assets/images/aws-eks-gitops-platform-architecture.png)

Folders by job: `terraform/` (AWS foundation), `gitops/` (desired state for Argo CD), `charts/` (app charts), `tests/` (policy checks), `.gitlab-ci.yml` (CI rules).

## Quick start

Short overview: [Getting started](docs/guides/getting-started.md).  
Step-by-step rebuild: [Setup topics 01–14](docs/guides/setup/README.md).  
Build sequence (optional): [Implementation plan](docs/guides/implementation-plan.md).  
Promote and tear down: [Deployment](docs/guides/deployment.md).

## Documentation map

| Topic | Entry |
|-------|--------|
| Architecture | [`docs/architecture.md`](docs/architecture.md) |
| Security | [`docs/security.md`](docs/security.md) |
| Operations | [`docs/operations.md`](docs/operations.md) |
| Decisions | [`docs/adr/`](docs/adr/0001-digest-only-gitops.md) |
| Guides | [`docs/guides/getting-started.md`](docs/guides/getting-started.md) · [`docs/guides/deployment.md`](docs/guides/deployment.md) |
| Implementation plan | [`docs/guides/implementation-plan.md`](docs/guides/implementation-plan.md) |
| Setup (01–14) | [`docs/guides/setup/`](docs/guides/setup/README.md) |
| Runbooks | [`docs/runbooks/`](docs/runbooks/README.md) |

## Scope and limits

This is a single AWS account and single region demo—not multi-cluster high availability, and not a service that stays online. Prod shares the same cluster as `dev` and `stage` (namespaces only).

Manual Argo CD sync is a deployment gate, not a substitute for GitLab approval controls; CODEOWNERS enforcement requires the corresponding project setting.

GitLab CI stays off unless you set `ENABLE_REFERENCE_CI` or `ENABLE_REPO_GATES` in `.gitlab-ci.yml`. That avoids failed runs after teardown. CI’s AWS trust is not yet limited to protected branches (OIDC `gitlab_ref_pattern` TODO in `terraform/modules/iam_gitlab_oidc`).

To build again, follow [setup 01–14](docs/guides/setup/README.md). This repo does not claim a formal security disclosure process; see [security](docs/security.md#what-is-intentionally-not-claimed).

## License

Apache 2.0 — see [`LICENSE`](LICENSE).
