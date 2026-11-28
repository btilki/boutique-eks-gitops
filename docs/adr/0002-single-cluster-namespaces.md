# ADR-0002: Single cluster with namespace environments

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 02  

## Context

`dev`, `stage`, and `prod` need enough separation for a production-oriented reference, under a short, cost-sensitive test window (one NAT, one EKS).

## Decision

Run one EKS cluster in `eu-central-1`. Environments are namespaces plus separate Git paths `gitops/envs/{dev,stage,prod}/`, separated by:

- Hostname scheme (ADR-0004)
- Sync policy (prod manual)
- CODEOWNERS on prod digests
- NetworkPolicy baseline

## Consequences

- Positive: Lower cost; simpler Terraform; faster teardown.
- Negative: Shared blast radius (node or control-plane failure hits all envs); not multi-account isolation.
- Rejected alternative: Three clusters — deferred until one cluster clearly becomes too limiting.
