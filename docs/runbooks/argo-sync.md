# Runbook — Argo CD sync stuck / OutOfSync

Audience: Operator  
Setup: Topic 06 · GitOps: [`../../gitops/README.md`](../../gitops/README.md)

## Purpose

Bring Git and the cluster back into alignment. Git stays the source of truth.

## Hard rules

| Do | Do not |
|----|--------|
| Fix Git first, then sync | Use `kubectl apply` for lasting fixes that drift from Git |
| Sync prod manually only when you intend to | Enable automated sync for prod “just for now” |
| Read Application conditions and events | Force replace without checking hooks and waves |

## Quick triage

```bash
argocd app list --grpc-web
argocd app get <APP> --grpc-web
kubectl -n argocd get applications
kubectl -n argocd logs -l app.kubernetes.io/name=argocd-application-controller --tail=100
```

## Checks (in order)

| # | Check | Action |
|---|--------|--------|
| 1 | Repo reachable | Verify Application `spec.source(s)` repoURL; check GitLab token or SSH |
| 2 | Path / chart exists | Confirm `path` or Helm multi-source values |
| 3 | Sync wave order | Platform waves must finish before workloads; wait until earlier apps are Healthy |
| 4 | Diff reason | In the Argo UI DIFF view — leftover placeholders? Missing CRD? |
| 5 | Prod policy | Prod apps: **no** automated sync — click SYNC or run `argocd app sync` |
| 6 | Finalizers / prune | Stuck deleting? Inspect resource finalizers |

## Prod-specific

```bash
# After a CODEOWNERS-approved digest MR merges to main:
argocd app sync <boutique-*-prod> --grpc-web
# Confirm syncPolicy still has no automated block:
argocd app get <boutique-*-prod> -o yaml | grep -A8 syncPolicy
```

## Common fixes

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| ComparisonError | Bad repo URL or credentials | Fix the repo secret; refresh the app |
| Sync failed / blocked | Kyverno deny | See [kyverno.md](kyverno.md) |
| Progressing forever | Rollout pause or PVC issue | See [canary.md](canary.md); check pod events |
| Always OutOfSync | Drift or need `ignoreDifferences` | Prefer fixing desired state in Git |
| Root app empty | Wrong app-of-apps path | Fix `gitops/bootstrap/root/` |

## Recovery

1. Identify the failing resource in the Argo UI.
2. Commit the fix to Git (digest, values, or manifest).
3. Refresh and sync (manual for prod).
4. Emergency only: apply a temporary ignore, then open a follow-up MR the same day.

## Related

- Setup: [`../guides/setup/06-argocd-bootstrap.md`](../guides/setup/06-argocd-bootstrap.md)
- Rollback: [`../operations.md#rollback`](../operations.md#rollback)