# ADR-0006: Cosign Sigstore keyless signing via GitLab OIDC

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 10  

## Context

Images pushed to ECR must be signed for supply-chain integrity. Long-lived cosign private keys in CI variables are easy to steal and hard to rotate. GitLab can issue OIDC tokens that Sigstore Fulcio uses for keyless signatures.

## Decision

- Use cosign 2.4.x with Sigstore keyless signing.
- Get identity from GitLab CI `id_tokens` → `SIGSTORE_ID_TOKEN` (audience `sigstore`).
- Do **not** store cosign private keys in GitLab CI variables for normal signing.
- Later verification (optional) matches Fulcio/Rekor identity to the GitLab project.

## Consequences

- Positive: No long-lived signing keys; signatures tied to GitLab identity; matches the “no static AWS keys” approach.
- Negative: Needs outbound access to Sigstore; offline / air-gap signing is not supported in v1.
- Follow-ups: Sign/verify flow in [`.gitlab-ci.yml`](../../.gitlab-ci.yml) and [`docs/security.md`](../security.md). Admission verify + SBOM → [ADR-0007](0007-admission-verify-and-sbom.md).
