# ADR-0009: Metric-driven frontend canary (AnalysisTemplates)

- Status: Accepted (scaffold)  
- Date: 2026-07-25  
- Setup: Topic 18 (scaffold; templates in Git; analysis off by default)  
- Related: Topic 12 (timed canary), ADR-0001  

## Context

Topic 12 validated ALB weight shifts using timed `pause` steps only. That pattern advances traffic on a clock and does not automatically roll back when canary pods fail health checks or HTTP smoke tests regress. Argo Rollouts AnalysisTemplates add job-based and Prometheus-based gates that can abort or promote a canary from measured signals.

## Decision

1. Ship ClusterAnalysisTemplates in Git (`frontend-http-smoke`, `frontend-pod-ready`) synced at wave 26.
2. Keep stage and prod frontend canaries on timed pauses by default (`canary.analysis.enabled: false`).
3. The frontend chart supports optional background analysis and alternate `analysis.steps` when analysis is turned on.
4. Provide example env overlays (`frontend-analysis.example.yaml`) for stage/prod—copy into live values after a rebuild proves the analysis path.

## Consequences

- Positive: A clear path to auto-abort on smoke-test or Prometheus failures while keeping digest-only GitOps unchanged.
- Negative: Smoke Jobs need cluster DNS resolution to the canary Service; the Prometheus template depends on the Topic 08 monitoring stack; metric lag can cause false failures if thresholds are tight.
- Follow-ups: Add HTTP success-rate analysis once Boutique exports RED metrics or blackbox probes; wire AnalysisRun notifications when SSO and notifications are enabled ([ADR-0008](0008-argocd-appprojects-sso.md)).