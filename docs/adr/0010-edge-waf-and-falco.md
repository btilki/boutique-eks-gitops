# ADR-0010: Optional edge WAF (Web Application Firewall) + runtime Falco (scaffold)

- Status: Accepted (scaffold)  
- Date: 2026-07-25  
- Setup: not in topics 01–14; scaffold off by default  

## Context

The reference edge stack stops at ACM, ALB, and NetworkPolicy, without AWS WAF (Web Application Firewall) or runtime threat detection. The load balancer controller IRSA role already permits WAFv2 associate and disassociate calls. Operators who rebuild the cluster for longer-lived use need a documented, opt-in path for edge and runtime controls that stays inexpensive when those features remain disabled.

## Decision

1. WAF (Web Application Firewall): The Terraform module `terraform/modules/waf` creates a REGIONAL WAFv2 Web ACL with AWS Managed Rules when `enable_waf = true` (default **false**). Attach the ACL through Ingress annotation `alb.ingress.kubernetes.io/wafv2-acl-arn` rather than hard-coding ALB ARNs in Terraform.
2. Falco: Helm values and an ApplicationSet example live under GitOps; Falco is **not** included in the live `platform-apps` ApplicationSet until explicitly enabled, to avoid DaemonSet cost and noise on short rebuilds.
3. On EKS 1.31, prefer the modern-bpf Falco driver.

## Consequences

- Positive: Edge and runtime controls are ready in Git without WAF or Falco charges on default rebuilds; WAF attachment via annotation works across multiple Boutique ALBs.
- Negative: AWS Managed Rules can false-positive on legitimate traffic; Falco needs rule tuning; WAF CloudWatch metrics add modest cost when WAF is on.
- Follow-ups: Scope WAF to the prod hostname where appropriate; route Falcosidekick to Slack or Alertmanager; consider an IP allowlist on the Argo UI as a lighter guard than full WAF.