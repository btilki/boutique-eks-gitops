# Tests — boutique-eks-gitops

Validation helpers and fixtures. **Not** a substitute for [setup topics 01–14](../docs/guides/setup/README.md) or [operations](../docs/operations.md).

| Path | Purpose | Status |
|------|---------|--------|
| `tests/policy/` | Kyverno fixtures + `unit/` CLI tests | Partial — live policies in `gitops/platform/kyverno/` |
| `tests/helm/` | Reserved for chart fixtures | Empty — use CI `helm_lint` / `helm lint charts/*` |
| `tests/smoke/` | Reserved for scripted smokes | Empty — use setup Validation sections |

## Local / CI entry points

```bash
make lint          # terraform fmt -check + portfolio doc spines
make docs-check    # portfolio docs, setup 01–14, ADRs, runbooks, key repo files

# Helm (matches GitLab test stage)
helm lint charts/frontend charts/cartservice charts/redis charts/checkoutservice \
  charts/productcatalogservice charts/currencyservice charts/paymentservice charts/shippingservice

# Offline policy unit tests (requires kyverno CLI)
kyverno test tests/policy/unit
```

GitLab CI also runs Gitleaks, Checkov (soft-fail), Kyverno `policy_test`, Trivy CRITICAL, cosign keyless sign, CycloneDX SBOM attest, and digest-MR path guards (see [`.gitlab-ci.yml`](../.gitlab-ci.yml) · [architecture](../docs/architecture.md) · [security](../docs/security.md)).

Do not add install-all or cluster-apply scripts here — [docs/guides/setup/](../docs/guides/setup/README.md) remains authoritative for bootstrap.
