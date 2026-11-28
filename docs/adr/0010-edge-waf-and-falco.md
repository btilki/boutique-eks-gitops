# ADR-0010: Optional edge WAF (Web Application Firewall) + runtime Falco (scaffold)

- Status: Accepted (scaffold)  
- Date: 2026-07-25  
- Setup: Topic 19 (scaffold; off by default)  

## Context

The reference edge was ACM + ALB + NetworkPolicy, without AWS WAF (Web Application Firewall) or runtime detection. LB Controller IRSA already allows WAFv2 associate/disassociate. Operators who rebuild for longer use need a documented path that stays cheap when left off.

## Decision

1. WAF (Web Application Firewall): Terraform module `terraform/modules/waf` creates a REGIONAL WAFv2 Web ACL with AWS Managed Rules when `enable_waf = true` (default **false**). Attach via Ingress annotation `alb.ingress.kubernetes.io/wafv2-acl-arn` (do not hard-code ALB ARNs in Terraform).
2. Falco: Helm values and an ApplicationSet example ship under GitOps; Falco is **not** in the live `platform-apps` ApplicationSet until you enable it (DaemonSet cost/noise).
3. Prefer the modern-bpf Falco driver on EKS 1.31.

## Consequences

- Positive: Edge and runtime controls are ready without paying for WAF/Falco on short rebuilds; annotation attach works with several Boutique ALBs.
- Negative: Managed WAF rules can false-positive; Falco needs tuning; WAF CloudWatch metrics add a little cost when enabled.
- Follow-ups: Scope WAF to the prod hostname only; Falcosidekick → Slack/Alertmanager; IP allowlist on Argo UI as a lighter option than full WAF.
