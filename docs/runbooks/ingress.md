# Runbook — Ingress / ALB / DNS down

Audience: Operator  
Setup: [Topic 05](../guides/setup/05-ingress-dns-tls.md), [09](../guides/setup/09-boutique-charts.md) · DNS/TLS: [ADR-0003](../adr/0003-tls-acm-alb.md) · [ADR-0004](../adr/0004-dns-hostname-scheme.md)

## Purpose

Restore public HTTPS for Boutique and platform hostnames (ACM plus ALB).

## Quick triage

```bash
# Replace HOST as needed
HOST=boutique.biroltilki.art   # or stage-boutique / dev-boutique / grafana / argocd

curl -I "https://${HOST}" || true
dig +short "$HOST"
kubectl get ingress -A | grep -E 'frontend|grafana|argocd' || true
```

## Checks (in order)

| # | Check | Command / action |
|---|--------|------------------|
| 1 | DNS points at ALB | `dig +short $HOST` → ALB CNAME/A |
| 2 | Ingress has ADDRESS | `kubectl -n <ns> get ingress -o wide` |
| 3 | ACM on listener | Annotation `certificate-arn`; AWS Console → ALB → Listeners → 443 |
| 4 | Target health | AWS Console → Target Groups → healthy targets |
| 5 | Pods Ready | `kubectl -n <ns> get pods -l app=frontend` (or app label) |
| 6 | LB controller | `kubectl -n kube-system get deploy aws-load-balancer-controller` |
| 7 | external-dns | `kubectl -n external-dns logs deploy/external-dns --tail=50` |

## Common fixes

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| NXDOMAIN | external-dns or hostname annotation | Fix the Ingress annotation; wait for DNS TTL |
| Timeout | Security group or subnet tags | Check LB controller IAM and subnet tag `kubernetes.io/role/elb` |
| SSL error | Wrong or missing ACM cert | Set `alb.ingress.kubernetes.io/certificate-arn` |
| 502/503 | No healthy targets | Check readiness probe; Rollout stuck (see [canary.md](canary.md)) |
| ADDRESS empty | Controller or IAM | Read Ingress events; verify IRSA role ARN |

## Security

- Do not open NodePorts or switch the ALB to HTTP-only for debugging.
- Fix target health first. Do not leave NetworkPolicies disabled for long.

## Related

- Setup: [`../guides/setup/05-ingress-dns-tls.md`](../guides/setup/05-ingress-dns-tls.md)
- Monitoring / alerts: [`gitops/platform/monitoring/README.md`](../../gitops/platform/monitoring/README.md)