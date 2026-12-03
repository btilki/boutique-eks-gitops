# ADR-0007: Admission signature verify + CycloneDX SBOM attestations

- Status: Accepted (scaffold)  
- Date: 2026-07-25  
- Setup: not in topics 01–14; scaffold in Git (SBOM + admission verify)  
- Supersedes follow-up in: [ADR-0006](0006-cosign-signing-mode.md)

## Context

[ADR-0006](0006-cosign-signing-mode.md) added Sigstore keyless cosign signing in GitLab CI, but signing in CI alone does not stop an unsigned or foreign image from running if admission only checks digest shape, ECR paths, and registry allowlists. Kyverno must also evaluate signatures and, where required, attestations before pods schedule.

An **SBOM** is a machine-readable inventory of components inside an image (packages, versions, licenses). **CycloneDX** is a widely used SBOM format here: Trivy generates it in CI and `cosign attest` attaches it to the image digest so the inventory travels with the artifact instead of living only as a CI log. Operators can use that SBOM for vulnerability and license review, and Kyverno can later require the attestation at admit time—first in **Audit**, then in **Enforce** once signed digests are proven.

## Decision

1. Admission: Kyverno `verifyImages` ClusterPolicies check Sigstore keyless signatures (and optionally CycloneDX attestations) for `*.dkr.ecr.eu-central-1.amazonaws.com/boutique-eks-gitops/*` in `dev` / `stage` / `prod`.
2. Default mode: Policies ship as `validationFailureAction: Audit` so Topic 09 bootstrap digests and an initial rebuild are not blocked. Switch to **Enforce** only after CI-signed (and attested) digests are demonstrated in each environment.
3. Identity: Fulcio subject must match GitLab project OIDC identity; issuer `https://gitlab.com`; Rekor `https://rekor.sigstore.dev`.
4. SBOM: GitLab CI builds CycloneDX with Trivy and attaches it with `cosign attest --type cyclonedx` using the same keyless identity as image signing. SBOM JSON is also retained as a CI artifact.
5. Non-goals here: SLSA builders beyond cosign attest, in-toto layout policies, offline Sigstore mirrors.

## Consequences

- Positive: CI produces keyless signatures and CycloneDX attestations, and policies live in Git. In **Audit** mode a verification miss is recorded but the pod may still schedule, so an unsigned bootstrap digest does not prevent recovery via rebuild.
- Negative: **Audit** still allows unsigned digests to run. **Enforce** would block them and therefore stays off until signed digests are proven. Admission checks need egress to Rekor/Fulcio (or a future mirror); webhooks add latency; turning **Enforce** on too early would block Boutique workloads.
- Follow-ups: Tighten `subjectRegExp` to `@refs/heads/main` (or protected tags); optionally require SBOM attestations under **Enforce** after signature enforcement is stable. Edge WAF / Falco → [ADR-0010](0010-edge-waf-and-falco.md).