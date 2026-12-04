# Operations

Day-2 guide for the **boutique-eks-gitops** reference platform. This page explains **how to operate** when a cluster exists. For step-by-step symptom fixes, use [`docs/runbooks/`](runbooks/README.md).

**Current state:** The closed reference architecture was **torn down**, so there is no live EKS cluster. The steps below describe the intended lifecycle. To build again, start with [getting-started](guides/getting-started.md) and [setup 01–14](guides/setup/README.md). Phase map: [implementation plan](guides/implementation-plan.md).

Related: [architecture](architecture.md) (install order and components) · [security](security.md) (CI and admission rules) · [guides/deployment.md](guides/deployment.md) (promotion summary).

## Day-2 overview

**In the repo**

| Topic | How it works |
|-------|----------------|
| Who deploys | Argo CD applies `gitops/`; **CI never** changes the cluster ([ADR-0001](adr/0001-digest-only-gitops.md)) |
| Environments | One cluster; namespaces `dev`, `stage`, `prod` ([ADR-0002](adr/0002-single-cluster-namespaces.md)) |
| Platform vs apps | ApplicationSets in `gitops/apps/`; sync waves 5→40 (`gitops/apps/README.md`) |
| Prod gate | Workload ApplicationSet sets `autoSync: false` for `prod` |
| Git protection | `CODEOWNERS` on `/gitops/envs/prod/**` (GitLab code-owner approval is **design intent**—see [security](security.md)) |

**Daily rhythm:** Merge to Git, check Argo CD health, sync when the policy allows it, confirm digests and ingress, then use monitoring and runbooks if something breaks.

**CI note:** With GitLab CI/CD variable `ENABLE_REFERENCE_CI=true`, default-branch pipelines may open **dev-only** digest MRs. Stage and prod still need human Git changes plus Argo CD sync ([security](security.md#supply-chain)).

## Deploy and promote

Short path only—detail in [guides/deployment.md](guides/deployment.md).

1. **Images:** Build or retag into project ECR (CI when enabled), scan (Trivy), sign/attest (cosign) per `.gitlab-ci.yml`.
2. **Dev pin:** Job `gitops_digest_mr` updates `gitops/envs/dev/values/<service>.yaml` and opens an MR (other paths are rejected).
3. **Argo:** Merge the MR; `dev` apps with auto-sync pick up digests (wave 40).
4. **Promote:** MR or copy **digest** fields (and needed ingress/canary values) into `gitops/envs/stage/`, then `gitops/envs/prod/`—still digest-only, no floating tags.
5. **Stage:** Auto-sync applies; frontend may use Rollouts + analysis templates (`gitops/platform/argo-rollouts/analysis/`).
6. **Prod:** After review and CODEOWNERS, merge prod values → **manual Sync** on prod apps in Argo CD.

**Do not:** Run `kubectl apply` or `argocd` from CI (blocked in the pipeline). Do not change prod on a laptop without committing to Git first.

## Rollback

Prefer **`git revert`** over one-off cluster edits, so Git stays the record of truth.

| Situation | Short action | More steps |
|-----------|--------------|------------|
| Bad digest in an env | Revert the promote MR (or put the old digest back in `gitops/envs/<env>/values/`) | [argo-sync.md](runbooks/argo-sync.md) |
| Prod not on the new digest | Confirm the merge landed; **Sync** the prod app by hand | [argo-sync.md](runbooks/argo-sync.md) |
| Canary went bad | Abort or pause the Rollout; revert the digest MR if needed | [canary.md](runbooks/canary.md) |
| Policy blocked the deploy | Fix the image (digest, registry, signature/SBOM) in Git | [kyverno.md](runbooks/kyverno.md) |

After rollback, check that `image.repository` + `image.digest` in Git match Argo, and that pods pass admission.

## Observability

**In the repo** ([ADR-0005](adr/0005-observability-on-cluster.md))

| Piece | Location |
|-------|----------|
| Metrics / dashboards / rules | `gitops/platform/monitoring/values-kube-prometheus.yaml`, `manifests/prometheusrule-boutique.yaml` |
| Logs | `gitops/platform/monitoring/loki/values.yaml` |
| Alerts | Alertmanager in the kube-prometheus stack; SMTP via External Secrets — `manifests/externalsecret-smtp.yaml` |
| Sync order | Wave 30 (Helm), 31 (manifests) |

**In this reference:** Email alerts only—no PagerDuty or other paging SaaS in the tree. Stack layout: [`gitops/platform/monitoring/README.md`](../gitops/platform/monitoring/README.md).

**Triage order:** Grafana/Loki → Prometheus rules → Argo app status → Kyverno events.

## Incident response

A light flow for a single-cluster reference—not a full incident program.

1. **Classify:** User-facing (ingress/TLS), deploy (Argo OutOfSync), policy (Kyverno deny), delivery (canary), or monitoring (missing alerts).
2. **Stop the bleed:** Pause bad promotes (hold prod sync; abort canary) before deep debug.
3. **Trust Git:** Compare `gitops/envs/` to the Argo diff. Use `kubectl` to **read** and for short checks—not for lasting fixes that never land in Git (see [argo-sync.md](runbooks/argo-sync.md)).
4. **Collect evidence:** Argo sync history, GitLab MR/commit, Kyverno events, ALB/target health, Rollout status.
5. **Where to go next:** Platform install order → platform apps; admission → Kyverno; AWS edge → [ingress.md](runbooks/ingress.md).

Admission and supply chain during incidents: [security](security.md).

## Disaster recovery / rebuild

**After teardown:** Terraform state and AWS objects from the reference run are **gone** unless you recreate them. Recovery means **rebuild from Git**, not failover to a warm standby.

| Phase | Entry |
|-------|--------|
| Stand up AWS + cluster | [setup 01–14](guides/setup/README.md) · overview [getting-started](guides/getting-started.md) |
| Bootstrap Argo + platform | Topics 05–08; `gitops/bootstrap/`; waves in `gitops/apps/README.md` |
| Restore digests / workloads | Topics 09–10; `gitops/envs/` |
| Validate promote path | Topics 11–13 · [deployment](guides/deployment.md) |
| Tear down again | Topic 14 · [teardown runbook](runbooks/teardown.md) |

**Design intent:** Remote state in S3/DynamoDB (see `terraform/backend.hcl.example`). Keep backend access safe separately. Destroy order is in the teardown runbook.

This reference project does **not** claim RTO/RPO numbers.

## Runbooks index

Use these for **commands and ordered checks**. For rebuild order, prefer [setup](guides/setup/README.md).

| Runbook | One-line description |
|---------|----------------------|
| [`runbooks/README.md`](runbooks/README.md) | Index table. |
| [`runbooks/argo-sync.md`](runbooks/argo-sync.md) | OutOfSync / stuck apps; manual prod sync; fix Git first. |
| [`runbooks/ingress.md`](runbooks/ingress.md) | HTTPS, ALB, external-dns, ACM checks. |
| [`runbooks/kyverno.md`](runbooks/kyverno.md) | Admission denials (digest, ECR allowlist, verify audit/enforce). |
| [`runbooks/canary.md`](runbooks/canary.md) | Frontend Rollout abort, stuck weights; roll back via Git. |
| [`runbooks/teardown.md`](runbooks/teardown.md) | Ordered destroy (GitOps prune → Terraform destroy). Use when a cluster exists again. |

Do not copy full runbook steps into this page—keep procedures in the runbook files.
