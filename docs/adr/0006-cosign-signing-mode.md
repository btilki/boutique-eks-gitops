# ADR-0006: Cosign Sigstore keyless signing via GitLab OIDC

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 10  

## Context

Every image pushed to ECR must be signed so supply-chain integrity can be verified later. Storing long-lived cosign private keys in CI variables is risky: they are easy to exfiltrate and awkward to rotate on a schedule. GitLab CI can instead mint short-lived OIDC tokens that Sigstore Fulcio accepts for keyless signatures, so signing identity comes from the pipeline rather than from static secrets.

## Decision

- Use cosign 2.4.x with Sigstore keyless signing.
- Obtain identity from GitLab CI `id_tokens` → `SIGSTORE_ID_TOKEN` with audience `sigstore`.
- Do **not** store cosign private keys in GitLab CI variables for routine signing.
- When verification is enabled, Fulcio/Rekor identity must match the expected GitLab project.

## Consequences

- Positive: No long-lived signing keys; signatures bind to GitLab identity; approach aligns with the “no static AWS keys” principle elsewhere in the repo.
- Negative: Pipelines need outbound access to Sigstore; offline or air-gapped signing is not supported in v1.
- Follow-ups: Sign/verify flow documented in [`.gitlab-ci.yml`](../../.gitlab-ci.yml) and [`docs/security.md`](../security.md). Admission verify and SBOM → [ADR-0007](0007-admission-verify-and-sbom.md).