# ADR-0008: Argo CD AppProjects + deferred SSO (Single Sign-On)/notifications

- Status: Accepted (scaffold)  
- Date: 2026-07-25  
- Setup: Topic 17 (scaffold; AppProjects are in Git; SSO examples only)  

## Context

The reference Argo CD install relied on the built-in `default` AppProject and local `admin` login, with Dex and notifications disabled. That keeps cost and complexity low for a short rebuild, but it does not separate platform controllers from application workloads or integrate with an external identity provider for SSO (Single Sign-On).

## Decision

1. AppProjects (in Git, synced):
   - `boutique-platform` — platform Helm/manifest apps (controllers, Kyverno, monitoring, …)
   - `boutique-workloads` — Boutique apps only in `dev` / `stage` / `prod`, with a tight resource allowlist
2. Root app and ApplicationSet objects may remain on `default` so AppProjects can bootstrap; child Applications use the named projects above.
3. SSO (Single Sign-On; Dex + GitLab OIDC) and Notifications are delivered as example values and ConfigMaps only. Bootstrap `values.yaml` keeps both **disabled** until IdP applications and secrets exist after a full rebuild.
4. RBAC examples map GitLab groups to Argo roles; once SSO is enabled, default new users toward `role:readonly`.

## Consequences

- Positive: Platform and workload sync rights are separated; shared admin passwords can be retired once SSO is live; notification hooks are ready for sync-failure alerts.
- Negative: Syncing applications before AppProjects exist will fail; enabling Dex adds IdP configuration work; notifications require careful secret handling.
- Follow-ups: Map Dex groups to real GitLab groups; optionally remove `default` destinations for workloads; IP allowlist / WAF on the Argo UI ([ADR-0010](0010-edge-waf-and-falco.md)).