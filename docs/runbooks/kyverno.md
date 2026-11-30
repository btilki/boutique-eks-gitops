# Runbook — Kyverno policy block

Audience: Operator  
Setup: Topic 07 · Policies: [`../../gitops/platform/kyverno/policies/`](../../gitops/platform/kyverno/policies/)

## Purpose

Unblock valid workloads that admission policy rejected, without weakening digest-only rules.

## Active policies (app namespaces)

| Policy | Effect |
|--------|--------|
| `deny-latest-tag` | Blocks `:latest` |
| `require-image-digest` | Requires `@sha256:…` |
| `ecr-registry-allowlist` | ECR `eu-central-1` only |
| `verify-image-signatures` | Cosign keyless (default **Audit**) |
| `verify-sbom-attestation` | CycloneDX attest (default **Audit**) |

## Quick triage

```bash
kubectl -n kyverno get pods
kubectl get clusterpolicy
kubectl get events -A --field-selector reason=PolicyViolation --sort-by='.lastTimestamp' | tail -30

# If create/update was denied, read the warning from kubectl/Argo
kubectl -n <ns> get events --sort-by='.lastTimestamp' | tail -40
```

## Checks (in order)

| # | Check | Action |
|---|--------|--------|
| 1 | Image reference | Must look like `ACCOUNT.dkr.ecr.eu-central-1.amazonaws.com/...@sha256:…` |
| 2 | Git values | `image.repository` plus `image.digest` — never `tag: latest` |
| 3 | Chart render | `helm template … \| grep image:` |
| 4 | Policy mode | Enforce vs Audit — do not switch to Audit just to ship `:latest` |
| 5 | Namespace scope | Confirm the policy applies to this env namespace |

## Common fixes

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Denied `:latest` | Tag slipped into the manifest | Pin digest in `gitops/envs/**` |
| Denied missing digest | Only `image: repo:tag` | Use `@sha256:` |
| Denied registry | Public GHCR/Docker Hub | Mirror or push to project ECR |
| Signature / SBOM Audit noise | Unsigned bootstrap or subject mismatch | Run signing CI; fix `subjectRegExp`; move to **Enforce** only after proof ([ADR-0007](../adr/0007-admission-verify-and-sbom.md)) |
| Rollout pods denied | Same rules as Deployment | Fix image in the Rollout pod template |
| Policy not loaded | AppSet path | Sync the `kyverno-policies` app |

## What not to do

| Anti-pattern | Why |
|--------------|-----|
| Delete ClusterPolicy to unblock | Removes the supply-chain gate |
| Add blanket exceptions for `*` | Defeats digest and ECR rules |
| `kubectl run` with public `:latest` in app namespaces | Use a throwaway namespace or a digest-pinned image |

## Recovery

Fix the image in Git, merge, then Argo sync (manual for prod). Re-test with [`tests/policy/deny-latest-pod.yaml`](../../tests/policy/deny-latest-pod.yaml) and expect deny.

## Related

- Setup: [`../guides/setup/07-security-baseline.md`](../guides/setup/07-security-baseline.md) · [ADR-0007](../adr/0007-admission-verify-and-sbom.md) · [security](../security.md)
- CI: [`.gitlab-ci.yml`](../../.gitlab-ci.yml) · [security](../security.md)