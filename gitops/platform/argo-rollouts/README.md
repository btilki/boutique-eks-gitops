# Argo Rollouts — progressive delivery controller

**Setup:** Topic [12](../../../docs/guides/setup/12-canary-rollouts.md) · analysis templates in-repo · **Pin:** controller **v1.8.2** · Helm chart **2.39.5**  
**Authority:** [ADR-0009](../../../docs/adr/0009-canary-analysis-templates.md) · Guide: [`docs/guides/setup/12-canary-rollouts.md`](../../../docs/guides/setup/12-canary-rollouts.md)

## Layout

| Path | Purpose |
|------|---------|
| `values.yaml` | Helm values for the Rollouts controller |
| `analysis/` | ClusterAnalysisTemplates (ADR-0009) |

## Sync

- ApplicationSet `platform-apps` → chart `argo-rollouts` (wave **25**)
- ApplicationSet `platform-manifests` → `argo-rollouts-analysis` (wave **26**)
- Namespace: `argo-rollouts` (created by sync)

## Workload usage

Boutique **frontend** on **stage** and **prod** uses a `Rollout` with ALB traffic splitting (`charts/frontend`). **dev** keeps a plain `Deployment` (`canary.enabled: false`).

Analysis is **off** by default (`canary.analysis.enabled: false`). Enable via `gitops/envs/*/values/frontend-analysis.example.yaml` after templates sync ([ADR-0009](../../../docs/adr/0009-canary-analysis-templates.md)).

## Optional CLI

```bash
kubectl argo rollouts version   # plugin optional but useful for status/abort
```
