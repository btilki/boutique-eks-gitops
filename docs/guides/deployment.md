# Deployment

This guide explains how images reach **prod** in this repository: CI updates Git, and Argo CD syncs the cluster. **CI never deploys** ([ADR-0001](../adr/0001-digest-only-gitops.md)).

More detail: [architecture](../architecture.md) · [operations](../operations.md). Full rebuild: [setup topics 01–14](setup/README.md). Phase map: [implementation plan](implementation-plan.md).

## Paths to production

| Step | How it works |
|------|----------------|
| Build / scan / sign | `.gitlab-ci.yml` stages `build` → `scan` → `sign` → `sbom` (set GitLab CI/CD variable `ENABLE_REFERENCE_CI=true` for default-branch pipelines) |
| Dev digest MR | Job `gitops_digest_mr` changes only `gitops/envs/dev/values/<service>.yaml` and opens an MR |
| Apply to cluster | Argo CD ApplicationSet `gitops/apps/workload-apps/boutique-applicationset.yaml` — `dev`/`stage` auto-sync; **`prod` manual** |

The Makefile does **not** deploy workloads. Use [`make lint` / `make docs-check`](../../Makefile) for local checks only (see [getting started](getting-started.md#prerequisites)).

## Promotion model

1. Merge the CI digest MR (or set digests by hand in Git after bootstrap).
2. Confirm that `dev` apps are **Synced** / Healthy ([argo-sync runbook](../runbooks/argo-sync.md)).
3. Promote **digest** values (and only the needed extras) with an MR to `gitops/envs/stage/values/`, then `gitops/envs/prod/values/`—using the same `image.repository` + `image.digest` shape the charts expect.
4. For **`prod`:** merge with `CODEOWNERS` on `/gitops/envs/prod/**`, then **Sync** prod apps by hand in Argo CD (no auto-sync for prod in the ApplicationSet).

Frontend on **stage/prod** may use Rollouts when `canary.enabled` is set in env values ([ADR-0009](../adr/0009-canary-analysis-templates.md)).

## Validation

| Area | Action |
|------|--------|
| CI gates on MR | Jobs: `helm_lint`, `gitleaks`, `checkov`, `policy_test` (`.gitlab-ci.yml`) |
| Admission | Kyverno policies in `gitops/platform/kyverno/policies/` — [kyverno runbook](../runbooks/kyverno.md) |
| Canary | Stuck or abort: [canary runbook](../runbooks/canary.md) |
| Edge | HTTPS / DNS: [ingress runbook](../runbooks/ingress.md) |
| Digest check | Compare Git `gitops/envs/<env>/values/` to Argo before you call prod done |

Alerts (email): [`gitops/platform/monitoring/README.md`](../../gitops/platform/monitoring/README.md) and [operations — Observability](../operations.md#observability).

## Teardown pointer

When you finish a paid reference run, use [setup topic 14](setup/14-teardown.md) and the [teardown runbook](../runbooks/teardown.md) (prune GitOps first, then Terraform destroy). Context: [operations](../operations.md).
