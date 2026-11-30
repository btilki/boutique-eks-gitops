# ADR-0001: Digest-only GitOps (Argo CD as sole deploy authority)

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 02  

## Context

Online Boutique on EKS needs releases that are easy to review and reason about. When deploys rely on moving tags such as `:latest`, or when CI runs `kubectl apply` or `argocd sync`, the cluster can drift from Git. That weakens the audit trail and grants the pipeline direct cluster access, which we want to avoid.

## Decision

- Git is the only deploy authority. Desired state lives under `gitops/` in this repo.
- Workload images use digest only (`image.digest`); never `:latest`.
- GitLab CI may build, scan, sign, and open MRs that change digests — it must **not** deploy to the cluster.
- Argo CD applies Git → cluster (app-of-apps + ApplicationSet). Prod sync is **manual**.

## Consequences

- Positive: Promotions stay reviewable in Git; rollback is a `git revert`; CI does not need cluster kubeconfig.
- Negative: Bootstrap requires a one-time ECR digest push (Topic 09) before the CI loop can run end to end.
- Follow-ups: Kyverno enforce (Topic 07); CI contract (Topic 10); ADR-0006 cosign mode (Topic 10).