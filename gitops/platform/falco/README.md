# Falco — runtime threat detection (ADR-0010 scaffold)
#
# **Not** installed until you add the ApplicationSet snippet and sync.
# Chart: https://falcosecurity.github.io/charts · pin in values / chart notes
#
# Prerequisites after rebuild: Topics 04–08 (cluster + observability helpful).
# Cost: DaemonSet on every node — enable only when you accept the footprint.

## Enable path

1. Add Falco chart repo + `falco` destination to AppProject `boutique-platform` ([ADR-0010](../../../docs/adr/0010-edge-waf-and-falco.md)).
2. Copy element from `gitops/apps/platform-apps/falco-applicationset-snippet.yaml.example`
   into `applicationset.yaml` generators list (or apply the example ApplicationSet).
3. Sync Application `falco`; verify pods in namespace `falco`.

## Related

- ADR: [`docs/adr/0010-edge-waf-and-falco.md`](../../../docs/adr/0010-edge-waf-and-falco.md)
- Security: [`docs/security.md`](../../../docs/security.md)
