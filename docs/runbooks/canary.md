# Runbook — Frontend canary abort / stuck

Audience: Operator  
Setup: [Topic 12](../guides/setup/12-canary-rollouts.md) · Rollback: [`../operations.md#rollback`](../operations.md#rollback)

## Purpose

Stop a bad frontend canary and send traffic back to stable. Apply the lasting fix in Git.

## Scope

| Env | Canary | Sync |
|-----|--------|------|
| `dev` | Off (Deployment) | Automated |
| `stage` | On (Rollout + ALB) | Automated |
| `prod` | On (Rollout + ALB) | **Manual** |

## Quick triage

```bash
NS=stage   # or prod
kubectl -n "$NS" get rollout frontend
kubectl -n "$NS" describe rollout frontend
kubectl argo rollouts get rollout frontend -n "$NS"   # optional plugin
kubectl -n "$NS" get svc,ingress | grep frontend
curl -I https://stage-boutique.biroltilki.art   # or boutique.biroltilki.art
```

## Abort (immediate)

```bash
NS=stage   # or prod
# Preferred (install kubectl-argo-rollouts plugin):
kubectl argo rollouts abort frontend -n "$NS"
```

Then fix Git every time so recovery lasts:

```bash
# Prefer: git revert of the digest promote MR (see docs/operations.md#rollback)
# Prod: after merge, manual Argo sync of prod apps
```

## Stuck progressing

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Paused by design | Timed `pause` step | Wait, or run `kubectl argo rollouts promote frontend -n $NS` if healthy |
| ImagePullBackOff | Bad digest or ECR | Fix digest in Git; sync |
| 503 mid-canary | Canary targets unhealthy | Confirm pods are Ready; see [ingress.md](ingress.md) |
| Weights not changing | ALB trafficRouting or Ingress name | Confirm Rollout `trafficRouting.alb.ingress: frontend` |
| AnalysisRun Failed | Smoke or Prom gate | `kubectl -n $NS get analysisrun`; fix URL/metrics or abort |
| Deployment + Rollout | Leftover Deployment | Delete leftover `deploy/frontend` once |

## Promote early (healthy)

```bash
kubectl argo rollouts promote frontend -n stage
```

When it is safe, finishing the timed steps is still preferable so you retain clear evidence.

## What not to do

| Anti-pattern | Why |
|--------------|-----|
| `kubectl set image` on the canary ReplicaSet | Creates drift; the next sync will fight you |
| Scale canary to 0 only | Git still points at a bad digest; the next promote repeats the failure |
| Enable prod auto-sync to “finish” the canary | Breaks the locked prod policy |

## Validation after recovery

```bash
kubectl -n "$NS" get rollout frontend
curl -fsS -o /dev/null -w "%{http_code}\n" "https://$( [ "$NS" = prod ] && echo boutique || echo ${NS}-boutique ).biroltilki.art"
# Confirm Git digests match what you intend
```

## Related

- Setup: [`../guides/setup/12-canary-rollouts.md`](../guides/setup/12-canary-rollouts.md) · analysis templates: `gitops/platform/argo-rollouts/analysis/` ([ADR-0009](../adr/0009-canary-analysis-templates.md))
- Argo sync: [`argo-sync.md`](argo-sync.md)
- Ingress: [`ingress.md`](ingress.md)