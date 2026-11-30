# ADR-0003: Public TLS via ACM on ALB

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 02  

## Context

Boutique and platform UIs must be reachable over public HTTPS. Making cert-manager with DNS-01 the primary issuer adds DNS challenges, issuer CRDs, and more failure modes. On AWS, ACM integrates cleanly with ALB, so we can terminate TLS without that extra stack on the critical path.

## Decision

- Primary public TLS: ACM certificates on ALBs (AWS Load Balancer Controller annotations).
- cert-manager: Installed for later needs, **not** the main path for public Boutique/platform hostnames in v1.

## Consequences

- Positive: Fewer DNS-01 failure modes; AWS handles ACM certificate renewal.
- Negative: Issuance and listener health depend on ACM and ALB targets; the TLS story is AWS-centric rather than portable across clouds.
- Follow-up: Topic 05 / [ADR-0004](0004-dns-hostname-scheme.md); summary in [`docs/architecture.md`](../architecture.md).