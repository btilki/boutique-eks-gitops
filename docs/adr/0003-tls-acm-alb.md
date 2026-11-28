# ADR-0003: Public TLS via ACM on ALB

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 02  

## Context

Boutique and platform UIs need public HTTPS. Using cert-manager DNS-01 as the main issuer adds extra moving parts (DNS challenges, issuer CRDs). ACM already works cleanly with ALB on AWS.

## Decision

- Primary public TLS: ACM certificates on ALBs (AWS Load Balancer Controller annotations).
- cert-manager: Installed for later needs, **not** the main path for public Boutique/platform hostnames in v1.

## Consequences

- Positive: Fewer DNS-01 failure modes; AWS renews ACM certs.
- Negative: Depends on ACM issuance and ALB target health; TLS story is AWS-centric, not multi-cloud.
- Follow-up: Topic 05 / [ADR-0004](0004-dns-hostname-scheme.md); summary in [`docs/architecture.md`](../architecture.md).
