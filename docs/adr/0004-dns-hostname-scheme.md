# ADR-0004: DNS hostname scheme under biroltilki.art

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 02  

## Context

Platform and application endpoints need stable DNS names so ACM validation, external-dns, and day-to-day operations all target the same hostnames.

## Decision

Use Route53 zone `biroltilki.art` with this fixed set:

```text
argocd.boutique.biroltilki.art
grafana.boutique.biroltilki.art
dev-boutique.biroltilki.art
stage-boutique.biroltilki.art
boutique.biroltilki.art
```

`boutique.biroltilki.art` is the prod storefront. Platform services use `*.boutique.biroltilki.art`. Environment storefronts use `{env}-boutique`, except prod, which has no prefix.

## Consequences

- Positive: One naming model; ACM SANs can cover the set; external-dns ownership stays unambiguous.
- Negative: Renames require coordinated ACM, Ingress, and doc updates — treat these names as locked for this reference.
- Follow-up: Topic 05 creates records via external-dns.