# Runbooks — boutique-eks-gitops

Short fix guides for a **live** reference cluster. Day-2 context: [operations.md](../operations.md).

| Runbook | When to use |
|---------|-------------|
| [argo-sync.md](argo-sync.md) | App OutOfSync, stuck sync, or prod not updating |
| [ingress.md](ingress.md) | HTTPS, ALB, or DNS problems |
| [kyverno.md](kyverno.md) | Pods blocked by admission policy |
| [canary.md](canary.md) | Canary stuck, abort, or bad traffic weight |
| [teardown.md](teardown.md) | Tear down the reference to stop cost |

Alerts (email / Alertmanager): [`gitops/platform/monitoring/README.md`](../../gitops/platform/monitoring/README.md) and [operations — Observability](../operations.md#observability).
