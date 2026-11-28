# ADR-0004: DNS hostname scheme under biroltilki.art

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 02  

## Context

Platform and app endpoints need stable DNS names for ACM, external-dns, and day-to-day ops.

## Decision

Use Route53 zone `biroltilki.art` with this fixed set:

```text
argocd.boutique.biroltilki.art
grafana.boutique.biroltilki.art
dev-boutique.biroltilki.art
stage-boutique.biroltilki.art
boutique.biroltilki.art
```

`boutique.biroltilki.art` is the prod storefront. Platform hosts use `*.boutique.biroltilki.art`. Env storefronts use `{env}-boutique`, except prod (no prefix).

## Consequences

- Positive: One clear naming model; ACM SANs can cover the set; external-dns ownership is clear.
- Negative: Renames need ACM + Ingress + docs changes — treat names as locked for this reference.
- Follow-up: Topic 05 creates records via external-dns.
