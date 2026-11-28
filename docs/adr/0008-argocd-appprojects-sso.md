# ADR-0008: Argo CD AppProjects + deferred SSO (Single Sign-On)/notifications

- Status: Accepted (scaffold)  
- Date: 2026-07-25  
- Setup: Topic 17 (scaffold; AppProjects are in Git; SSO examples only)  

## Context

Reference Argo CD used the built-in `default` AppProject and local `admin` login (`dex.enabled: false`, `notifications.enabled: false`). That is enough for a short, low-cost reference, but it does not separate platform vs workloads or give SSO (Single Sign-On)–friendly identity.

## Decision

1. AppProjects (in Git, synced):
   - `boutique-platform` — platform Helm/manifest apps (controllers, Kyverno, monitoring, …)
   - `boutique-workloads` — Boutique apps only in `dev` / `stage` / `prod`, with a tight resource allowlist
2. Root app + ApplicationSet objects may stay on `default` so AppProjects can bootstrap; child Applications use the named projects.
3. SSO (Single Sign-On; Dex + GitLab OIDC) and Notifications ship as example values/ConfigMaps only. Bootstrap `values.yaml` keeps them **disabled** until IdP apps and secrets exist after a rebuild.
4. RBAC examples map GitLab groups to Argo roles; once SSO is on, default toward `role:readonly`.

## Consequences

- Positive: Clear split of platform vs app sync rights; path to drop a shared admin password; hooks for sync-failure alerts.
- Negative: Wrong sync order (apps before AppProjects) fails; Dex adds IdP work; notifications need careful secrets.
- Follow-ups: Map Dex groups to real GitLab groups; optionally remove `default` destinations for workloads; IP allowlist / WAF on Argo UI ([ADR-0010](0010-edge-waf-and-falco.md)).
