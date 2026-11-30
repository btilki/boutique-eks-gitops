# Runbooks — boutique-eks-gitops

These guides help you fix common problems on a **live** reference cluster. For day-2 context, see [operations.md](../operations.md).

| Runbook | When to use |
|---------|-------------|
| [argo-sync.md](argo-sync.md) | An app is OutOfSync, sync is stuck, or prod is not updating |
| [ingress.md](ingress.md) | HTTPS, ALB, or DNS is failing |
| [kyverno.md](kyverno.md) | Admission policy is blocking pods |
| [canary.md](canary.md) | The canary is stuck, you need to abort, or traffic weights are wrong |
| [teardown.md](teardown.md) | You are tearing down the reference environment to stop cost |

Email and Alertmanager routing: [`gitops/platform/monitoring/README.md`](../../gitops/platform/monitoring/README.md) and [operations — Observability](../operations.md#observability).