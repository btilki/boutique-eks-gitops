# ADR-0002: Single cluster with namespace environments

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 02  

## Context

`dev`, `stage`, and `prod` must stay distinguishable for a production-oriented reference, while the test window stays short and cost-sensitive. We run one NAT gateway and one EKS cluster rather than spreading cost across three control planes.

## Decision

Run one EKS cluster in `eu-central-1`. Environments are namespaces plus separate Git paths `gitops/envs/{dev,stage,prod}/`, separated by:

- Hostname scheme (ADR-0004)
- Sync policy (prod manual)
- CODEOWNERS on prod digests
- NetworkPolicy baseline

## Consequences

- Positive: Lower cost, simpler Terraform, and faster teardown than operating three clusters.
- Negative: A node or control-plane failure affects all environments; there is no multi-account isolation.
- Rejected alternative: Three clusters — deferred until a single cluster clearly becomes too limiting.