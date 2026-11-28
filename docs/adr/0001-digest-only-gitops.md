# ADR-0001: Digest-only GitOps (Argo CD as sole deploy authority)

- Status: Accepted  
- Date: 2026-07-18  
- Setup: Topic 02  

## Context

We need clear, reviewable releases for Online Boutique on EKS. Deploys that use moving tags (`:latest`) or that let CI run `kubectl apply` / `argocd sync` cause drift. They also weaken the audit trail and give the pipeline direct cluster access.

## Decision

- Git is the only deploy authority. Desired state lives under `gitops/` in this repo.
- Workload images use digest only (`image.digest`); never `:latest`.
- GitLab CI may build, scan, sign, and open MRs that change digests — it must **not** deploy to the cluster.
- Argo CD applies Git → cluster (app-of-apps + ApplicationSet). Prod sync is **manual**.

## Consequences

- Positive: Reviewable promotions; rollback with `git revert`; CI needs no cluster kubeconfig.
- Negative: First bootstrap needs a one-time ECR digest push (Topic 09) before the CI loop works.
- Follow-ups: Kyverno enforce (Topic 07); CI contract (Topic 10); ADR-0006 cosign mode (Topic 10).
