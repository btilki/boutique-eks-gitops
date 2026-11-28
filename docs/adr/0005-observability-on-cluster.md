# ADR-0005: On-cluster observability (no CloudWatch / PagerDuty / OTel in v1)

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 02  

## Context

The reference needs metrics, logs, and alerts without extra AWS observability cost or a paging vendor. Distributed tracing is useful but out of scope for v1 (GitOps depth comes first).

## Decision

- Metrics / UI / alerts: kube-prometheus-stack (Prometheus, Grafana, Alertmanager)
- Logs: Grafana Loki
- Alert routing: Alertmanager → email (SMTP secrets via External Secrets)
- Out of v1: CloudWatch, PagerDuty, OpenTelemetry / Tempo traces

## Consequences

- Positive: Lower cost; dashboards live in Git; email proves alerting for Milestone 2.
- Negative: You run retention and capacity on `m6i.large` nodes yourself; no traces for deep latency debug.
- Follow-up: Topic 08 installs the stack; ops notes in [`docs/operations.md`](../operations.md#observability) · [`gitops/platform/monitoring/README.md`](../../gitops/platform/monitoring/README.md).
