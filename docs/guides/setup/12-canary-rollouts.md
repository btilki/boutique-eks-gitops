# 12 — Canary rollouts

Audience: Implementer  
Estimated time: 1.5–2.5 hours  
Prerequisites: [11 — Promotion](11-promotion.md) complete (stage/prod digests promotable)  
Creates: [`gitops/platform/argo-rollouts/`](../../../gitops/platform/argo-rollouts/), frontend `Rollout` + ALB services, stage/prod canary values  
Related: [deployment flow](../../architecture.md#deployment-flowchart) · [operations — Rollback](../../operations.md#rollback) · FR-09  
Pins: Argo Rollouts v1.8.2 · Helm chart 2.39.5 ([`platform-apps/applicationset.yaml`](../../../gitops/apps/platform-apps/applicationset.yaml) · [pin matrix](../../architecture.md#pin-matrix))

---

## Topic goal

Install Argo Rollouts and run progressive frontend delivery with ALB traffic splitting on stage and production. The dev environment stays on a plain Deployment for faster digest feedback.

## Why this topic is required

FR-09 requires canary behaviour on stage and prod. Without Rollouts and ALB weight steps, every digest promotion becomes an all-or-nothing cutover.

## Before you begin

- Topics 09–11 done: Boutique charts synced; promotion and CODEOWNERS work; prod manual sync discipline in place.
- AWS LB Controller healthy (Topic 05); Ingress `target-type: ip` already set on frontend.
- Topic 12 files on `main` (this guide and repo files).
- Optional: install `kubectl-argo-rollouts` for easier status and abort commands.

**Cost:** Extra canary pods run briefly during weight steps. The Rollouts controller itself adds only a small steady footprint.

**Idempotent:** Re-syncing the Rollouts application is safe. The first switch from Deployment to Rollout may require a one-time prune of the old Deployment (Step 12.2).

---

## Step 12.1: Sync Argo Rollouts controller

### Goal

Install the Rollouts controller (CRDs and controller) via ApplicationSet wave 25.

### Why this step is required

The `Rollout` CRD and controller must exist before stage and production frontend charts can render `kind: Rollout` instead of `Deployment`.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"

# Confirm AppSet lists argo-rollouts
grep -A6 'name: argo-rollouts' gitops/apps/platform-apps/applicationset.yaml

# After merge to main (or force refresh):
argocd app sync argo-rollouts --grpc-web
kubectl -n argo-rollouts get deploy,pods
kubectl get crd rollouts.argoproj.io
```

Expected duration: 1–3 minutes.

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Argo CD UI |
| Navigation | Application argo-rollouts → SYNC if needed |
| Verification | Healthy; pods Ready in `argo-rollouts` |

### Expected output

Controller Ready; `rollouts.argoproj.io` CRD present.

### Validation

```bash
kubectl -n argo-rollouts rollout status deploy/argo-rollouts --timeout=180s
kubectl api-resources | grep -E 'rollout|analysis'
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| App missing | AppSet not refreshed | Sync root / `platform-apps` ApplicationSet |
| Chart pull fail | Repo URL / network | Confirm `https://argoproj.github.io/argo-helm` reachable from cluster |
| CRD conflict | Prior manual install | Align to chart `installCRDs: true` or adopt existing CRDs carefully |

### Recovery

Fix values or AppSet pin; re-sync `argo-rollouts`.

### Best practices

Keep the Rollouts dashboard disabled (values already set).

### Security notes

The controller needs cluster RBAC to manage ReplicaSets, Services, and Ingress annotations. Use chart defaults; do not widen permissions without a reason.

---

## Step 12.2: Frontend Rollout + ALB wiring

### Goal

Confirm the frontend chart emits a `Rollout` (not `Deployment`) when `canary.enabled: true`, with stable, canary, and root Services and Ingress `use-annotation` backend.

### Why this step is required

ALB canary traffic splitting depends on Rollouts patching Ingress action annotations and maintaining stable, canary, and root Services.

### Commands

```bash
# Template check (no cluster required)
helm template frontend charts/frontend \
  -f gitops/envs/stage/values/frontend.yaml \
  | grep -E 'kind: (Rollout|Deployment|Service|Ingress)'

# Expect: Rollout, three Services (frontend, frontend-canary, frontend-root), Ingress
# Dev must still be Deployment:
helm template frontend charts/frontend \
  -f gitops/envs/dev/values/frontend.yaml \
  | grep -E 'kind: (Rollout|Deployment)'
```

### Migration note (first enable on a live env)

If stage or prod already have `Deployment/frontend`, the chart stops rendering it when canary is enabled. Let Argo prune the old object, or delete it once after sync:

```bash
# Only if the old Deployment remains after first canary sync
kubectl -n stage get deploy frontend 2>/dev/null && \
  kubectl -n stage delete deploy frontend --wait=false
# Repeat for prod after manual sync if needed
```

Prefer Argo prune when the Application has `prune: true`.

### GUI instructions (if applicable)

N/A for template check; Argo UI lists frontend app resources after sync.

### Expected output

Stage and prod values set `canary.enabled: true`; chart templates include `rollout.yaml` and the ALB root Ingress path.

### Validation

```bash
test -f charts/frontend/templates/rollout.yaml
grep -q 'canary.enabled' charts/frontend/templates/rollout.yaml
grep -q 'use-annotation' charts/frontend/templates/ingress.yaml
grep -q 'enabled: true' gitops/envs/stage/values/frontend.yaml
grep -q 'enabled: true' gitops/envs/prod/values/frontend.yaml
grep -q 'enabled: false' gitops/envs/dev/values/frontend.yaml
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Still Deployment on stage | Overlay not merged / wrong values file | Confirm ApplicationSet valueFiles include env overlay |
| Ingress 503 | Root service / action annotation missing | Confirm Rollouts patched `alb.ingress.kubernetes.io/actions.frontend-root` |
| Two controllers fighting | Deployment + Rollout both exist | Delete leftover Deployment |

### Recovery

Set `canary.enabled: false` temporarily to restore the Deployment path; fix wiring; re-enable.

### Best practices

Keep service port **8080** the same on stable, canary, root Services and on Rollout `servicePort`.

### Security notes

Kyverno digest policies still apply to Rollout pods. Images stay `repository@digest`.

---

## Step 12.3: Enable and observe canary on stage

### Goal

Sync stage frontend, trigger a digest change or promote, and watch canary weights move.

### Why this step is required

Observing weight progression on stage confirms ALB wiring and digest updates before you run a slower production canary under manual sync.

### Commands

```bash
# After chart+values on main — stage auto-syncs
argocd app get boutique-frontend-stage --grpc-web   # name may vary; use: argocd app list | grep stage

kubectl -n stage get rollout,svc,ingress
kubectl -n stage describe rollout frontend

# Optional plugin:
kubectl argo rollouts get rollout frontend -n stage
kubectl argo rollouts status frontend -n stage

# During a digest change, watch weights:
watch -n5 'kubectl -n stage get rollout frontend -o jsonpath="{.status.canary.weights}" ; echo'

curl -I https://stage-boutique.biroltilki.art
```

To run a canary without a full CI cycle: open a promote MR that only changes `image.digest` in `gitops/envs/stage/values/frontend.yaml` to a known-good newer digest (Topic 11 rules).

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Argo CD UI |
| Navigation | Stage frontend Application → Healthy; Events |
| Verification | HTTPS storefront still responds during pauses |

### Expected output

Rollout moves through `setWeight` steps (20 → 50 → 100 on stage) with pauses. The host stays healthy.

### Validation

```bash
kubectl -n stage get rollout frontend -o wide
kubectl -n stage get pods -l app=frontend
curl -fsS -o /dev/null -w "%{http_code}\n" https://stage-boutique.biroltilki.art
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Stuck in Progressing | Image pull / readiness | Check events; digest/ECR |
| Weights never change | ALB trafficRouting misconfig | Verify Ingress name matches Rollout; root service + action |
| Pause forever | Step is bare `pause: {}` | Our values use timed pauses; promote if someone removed duration |

### Recovery

```bash
kubectl argo rollouts abort frontend -n stage
# Then git revert the digest MR (preferred) — see Step 12.5
```

### Best practices

Run at least one full canary on stage before opening a prod MR.

### Security notes

Stage is non-prod. Use it to confirm Kyverno and Rollouts work together on canary pods.

---

## Step 12.4: Enable canary on prod (manual sync)

### Goal

Apply prod frontend Rollout and canary through manual Argo sync after a CODEOWNERS-approved MR.

### Why this step is required

FR-09 includes production. Production Rollouts must apply only after a CODEOWNERS-approved merge and a deliberate manual Argo sync.

### Commands

```bash
# 1) Merge chart + prod canary values (CODEOWNERS if touching gitops/envs/prod/**)
# 2) Manual sync ONLY for prod frontend (and siblings if needed)
argocd app sync boutique-frontend-prod --grpc-web   # adjust name via: argocd app list | grep prod

kubectl -n prod get rollout,svc,ingress
kubectl argo rollouts get rollout frontend -n prod

# Trigger canary by merging a digest promote MR (stage → prod), then manual sync again
curl -I https://boutique.biroltilki.art
```

Prod canary steps are slower than stage (10 → 30 → 50 → 100 with 120s pauses).

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Argo CD UI |
| Navigation | Prod frontend Application → SYNC (manual) |
| Verification | Rollout Progressing → Healthy; shop HTTPS OK |

### Expected output

Prod Rollout exists. Canary runs only after manual sync of a digest change. Traffic eventually reaches full weight on stable.

### Validation

```bash
kubectl -n prod get rollout frontend
curl -fsS -o /dev/null -w "%{http_code}\n" https://boutique.biroltilki.art
# Confirm Application still has no automated sync:
argocd app get boutique-frontend-prod -o yaml | grep -A5 syncPolicy || true
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Nothing happens after MR | Forgot manual sync | Sync prod app in UI/CLI |
| Auto-synced unexpectedly | Wrong Application syncPolicy | Fix workload AppSet — prod must stay manual |

### Recovery

Abort Rollout, `git revert` the digest MR, and manual sync (Step 12.5).

### Best practices

Watch the first prod canary live. Do not leave a canary mid-flight overnight without a plan.

### Security notes

CODEOWNERS `@btilki` still gates prod path merges. Canary does not skip review.

---

## Step 12.5: Abort and promote recovery path

### Goal

Know how to abort: revert the digest in Git for a lasting fix; use Rollout abort when you need an immediate stop.

### Why this step is required

A bad canary must roll back to the last stable ReplicaSet without `kubectl set image`, using Git revert as the lasting source-of-truth fix.

### Commands

```bash
# Immediate stop of progressive delivery (cluster):
kubectl argo rollouts abort frontend -n stage   # or -n prod

# Source of truth (required for lasting fix):
# Follow docs/operations.md — git revert the digest MR, merge, then:
#   stage: wait for auto-sync
#   prod:  manual Argo sync

kubectl argo rollouts status frontend -n stage
```

Promote (finish early) if healthy:

```bash
kubectl argo rollouts promote frontend -n stage
```

Let timed steps finish when you are collecting evidence for Topic 13.

### GUI instructions (if applicable)

N/A — CLI abort plus GitLab revert MR.

### Expected output

Traffic returns to the previous stable ReplicaSet. Git digests match what Argo serves after sync.

### Validation

```bash
grep -qi 'canary' docs/operations.md
test -f docs/operations.md
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Abort then sync re-triggers bad canary | Git still has bad digest | Revert/fix digests in Git first |
| Drift | Manual kubectl image change | Undo; fix via Git only |

### Recovery

Known-good digest pin MR (see [`docs/operations.md`](../../operations.md)).

### Best practices

Treat abort as emergency relief. Always close the loop with a Git change.

### Security notes

Prod revert MRs still need CODEOWNERS when touching `gitops/envs/prod/**`.

---

## Step 12.6: Topic validation (gate to Topic 13)

### Goal

Confirm FR-09: Rollouts installed; stage and prod frontend canaries observed; abort path documented.

### Why this step is required

The Topic 13 production readiness checklist expects evidence that Rollouts, ALB weights, and abort paths were exercised on stage and prod.

### Commands

```bash
kubectl -n argo-rollouts get deploy
kubectl -n stage get rollout frontend
kubectl -n prod get rollout frontend
curl -I https://stage-boutique.biroltilki.art
curl -I https://boutique.biroltilki.art

# Chart contract
test -f charts/frontend/templates/rollout.yaml
grep -q 'enabled: true' gitops/envs/stage/values/frontend.yaml
grep -q 'enabled: true' gitops/envs/prod/values/frontend.yaml
```

### Validation checklist

- [ ] `argo-rollouts` Application Healthy; CRD present
- [ ] Stage frontend is a `Rollout` with ALB canary services
- [ ] Prod frontend is a `Rollout`; sync remains manual
- [ ] At least one canary weight progression observed on stage
- [ ] Prod canary exercised (or ready) after manual sync
- [ ] Abort = Rollout abort + Git revert documented
- [ ] Dev still `canary.enabled: false` (Deployment)

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Prod still Deployment | Values not synced | Manual sync prod after merge |
| Dev accidentally canary | Overlay mistake | Keep `canary.enabled: false` on dev |

### Recovery

Re-run the failed step. Save screenshots or URLs for the Topic 13 checklist.

### Best practices

Keep Rollout `kubectl describe` or plugin status output for the checklist.

### Security notes

Confirm no `:latest` and that digests stay enforced on canary pods.

---

## End-of-topic validation

| Check | Command / evidence |
|-------|-------------------|
| Controller | `kubectl -n argo-rollouts get pods` |
| Stage Rollout | `kubectl -n stage get rollout frontend` |
| Prod Rollout | `kubectl -n prod get rollout frontend` |
| HTTPS | curl stage + prod hosts |
| Dev non-canary | `grep enabled: false gitops/envs/dev/values/frontend.yaml` |

**Cost check:** Canary pods are temporary; the controller stays on but stays small. Teardown is still Topic 14.

---

## Troubleshooting matrix

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `no matches for kind Rollout` | Controller/CRD not synced | Step 12.1 |
| ALB 502/503 mid-canary | Target health / readiness | Check canary pods Ready; SG |
| Annotation not updating | Wrong Ingress name in Rollout | Must match `frontend` Ingress metadata.name |
| Kyverno deny | Bad image ref | Digest-only ECR image |
| Deployment orphan | Prune disabled / race | Delete old Deployment once |

---

## What you achieved

- Argo Rollouts v1.8.2 running on the cluster (ApplicationSet wave 25)
- Frontend progressive delivery on stage and prod through ALB weight steps
- Dev unchanged on a Deployment for fast digest feedback from CI
- Abort and recovery documented with Rollout abort plus Git revert

## Next topic

**[13 — Production readiness](13-production-readiness.md)** (next).