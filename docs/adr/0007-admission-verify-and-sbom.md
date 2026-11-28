# ADR-0007: Admission signature verify + CycloneDX SBOM attestations

- Status: Accepted (scaffold)  
- Date: 2026-07-25  
- Setup: Topic 15 (scaffold; not in portfolio setup 01–14)  
- Supersedes follow-up in: [ADR-0006](0006-cosign-signing-mode.md)

## Context

ADR-0006 added Sigstore keyless cosign signing in GitLab CI. Signing alone does not stop an unsigned or foreign image if Kyverno only checks digest/ECR shape and registry allowlists—admission still needs a signature (and optionally attestation) check.

An **SBOM** (Software Bill of Materials) is a machine-readable inventory of what went into an image (packages, versions, licenses). **CycloneDX** is one common SBOM format; this repo builds it with Trivy and attaches it to the image digest with `cosign attest` so the list travels with the artifact, not only as a loose CI log. Operators use that SBOM for vulnerability and license review; Kyverno can later require the attestation at admit time (Audit first, then Enforce).

## Decision

1. Admission: Kyverno `verifyImages` ClusterPolicies check Sigstore keyless signatures (and optionally CycloneDX attestations) for `*.dkr.ecr.eu-central-1.amazonaws.com/boutique-eks-gitops/*` in `dev` / `stage` / `prod`.
2. Default mode: Policies ship as `validationFailureAction: Audit` so Topic 09 bootstrap digests and a first rebuild are not blocked. Switch to **Enforce** only after CI-signed (and attested) digests are proven.
3. Identity: Fulcio subject must match GitLab project OIDC identity; issuer `https://gitlab.com`; Rekor `https://rekor.sigstore.dev`.
4. SBOM: GitLab CI builds CycloneDX with Trivy and attaches it with `cosign attest --type cyclonedx` using the same keyless identity as signing. SBOM JSON is also kept as a CI artifact.
5. Non-goals here: SLSA builders beyond cosign attest, in-toto layout policies, offline Sigstore mirrors.

## Consequences

- Positive: CI produces keyless signatures and CycloneDX attestations. Policies live in Git. **Audit** records a miss but still allows the pod, so an unsigned bootstrap digest does not lock out a rebuild.
- Negative: **Audit** still allows unsigned digests to schedule. **Enforce** would block them—and stays off until signed digests are proven. Admission needs egress to Rekor/Fulcio (or a future mirror); webhooks add latency; Enforce too early blocks Boutique.
- Follow-ups: Tighten `subjectRegExp` to `@refs/heads/main` (or protected tags); optional Enforce for SBOM after signature Enforce is stable. Edge WAF / Falco → [ADR-0010](0010-edge-waf-and-falco.md).
