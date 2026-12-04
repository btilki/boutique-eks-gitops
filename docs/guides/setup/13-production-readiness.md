# 13 — Production readiness

Audience: Implementer / operator  
Estimated time: 1–2 hours  
Prerequisites: [12 — Canary rollouts](12-canary-rollouts.md) complete (stage + prod canary proven or ready)  
Creates / owns: [`docs/guides/setup/13-production-readiness.md`](13-production-readiness.md), runbooks set under [`docs/runbooks/`](../../runbooks/), M3 sign-off cross-checked against [implementation plan](../implementation-plan.md) phase map  
Milestone: M3 — Production path proven

---

## Topic goal

Prove the production path end to end and capture evidence: a green checklist, usable runbooks, and a full digest → promote → production manual sync and canary sequence. Move to **teardown (Topic 14)** immediately afterward.

## Why this topic is required

FR-10 requires operability artifacts and a path you have actually executed, not only configured. Do not mark the cluster complete without evidence. **Do not leave billable resources running** after tests; FR-11 and Topic 14 expect prompt teardown.

## Before you begin

- Topics 01–12 complete on the cluster, or you are adding evidence as you finish Topics 01–12.
- Access to GitLab MRs, Argo UI/CLI, cluster `kubectl`, and the inbox used for Alertmanager.
- Topic 13 files on `main` (this guide, checklist, and runbooks).

**Cost:** This topic does not add new always-on resources. The existing cluster still costs roughly $15–20 per day until Topic 14 destroys it.

**Idempotent:** You can re-walk the checklist safely. Do not record PASS without attached evidence for each Must row.

---

## Production readiness checklist (sections A–E)

Use this table during Steps 13.1–13.3. **PASS** requires every **Must** row marked done with a short evidence note (URL, timestamp, redacted screenshot path, or pasted command output). **Should** rows are recommended for interview or audit packs; they do not block PASS.

Legend: **Must** = blocks M3 sign-off · **Should** = optional evidence.

### Section A — Foundation and edge (Topics 03–05)

| ID | Req | Check | Evidence (fill on rebuild) | Done |
|----|-----|-------|------------------------------|------|
| A1 | Must | Remote Terraform state in use (`terraform init` against S3 backend; no local-only state for prod env) | e.g. `terraform version` + backend bucket name (redact account) | ☐ |
| A2 | Must | EKS cluster Active; managed nodes **Ready** (expect ≈3) | `kubectl get nodes` output or console crop | ☐ |
| A3 | Must | Project ECR repos present; GitLab CI IAM role is **ECR-only** (no EKS admin in CI policy) | `terraform output` gitlab role ARN; `aws sts get-caller-identity` from CI build job | ☐ |
| A4 | Must | Ingress stack Healthy: AWS LB controller, external-dns, cert-manager pods Ready | `kubectl -n external-dns get pods` (and sibling checks) or Argo app status | ☐ |
| A5 | Must | ACM certificate **ISSUED**; public HTTPS succeeds on Boutique hosts | `curl -I` for dev/stage/prod hosts (200/302); see [ADR-0004](../../adr/0004-dns-hostname-scheme.md) | ☐ |
| A6 | Should | Smoke ingress path exercised once (Topic 05 M1) | Session note or `curl` output from smoke host | ☐ |
| A7 | Must | **Prod** workload and namespace apps have **no automated sync** (`autoSync: false` for `prod` in ApplicationSets) | Argo CD app list or `kubectl -n argocd get app -o yaml` grep; screenshot optional | ☐ |

Setup refs: [03-remote-state](03-remote-state.md) · [04-network-eks-ecr-iam](04-network-eks-ecr-iam.md) · [05-ingress-dns-tls](05-ingress-dns-tls.md).

### Section B — GitOps and workloads (Topics 06, 09)

| ID | Req | Check | Evidence (fill on rebuild) | Done |
|----|-----|-------|------------------------------|------|
| B1 | Must | Argo CD installed; UI reachable over HTTPS; admin credential rotated off default | UI URL + date accessed; see [06-argocd-bootstrap](06-argocd-bootstrap.md) | ☐ |
| B2 | Must | `root` Application Synced; platform ApplicationSet apps **Healthy** (waves through monitoring) | Argo dashboard or `kubectl -n argocd get applications` | ☐ |
| B3 | Must | Namespaces `dev`, `stage`, `prod` exist; Boutique `*-dev` / `*-stage` sync as designed; `*-prod` wait for manual sync | App sync policy screenshot or CLI list | ☐ |
| B4 | Must | Dev storefront loads over HTTPS (`dev-boutique…`) | MR merged for dev digests; [09-boutique-dev-homepage](../../../assets/images/setup/09-boutique-dev-homepage.png) or fresh crop | ☐ |
| B5 | Must | No `:latest` in `gitops/envs/**/values/*.yaml` | `grep -R ':latest' gitops/envs` → empty or documented exception | ☐ |
| B6 | Must | Running Boutique workloads use **digest** pins (not floating tags) | `kubectl get pods -n dev -o jsonpath=…` or Kyverno already enforced per Topic 07 | ☐ |
| B7 | Should | Argo repo credential uses GitLab token/SSH — token **not** in Git history | Topic 06 checklist note | ☐ |

Setup refs: [06-argocd-bootstrap](06-argocd-bootstrap.md) · [09-boutique-charts](09-boutique-charts.md).

### Section C — Security baseline (Topic 07)

| ID | Req | Check | Evidence (fill on rebuild) | Done |
|----|-----|-------|------------------------------|------|
| C1 | Must | Kyverno controller Healthy | `kubectl -n kyverno get pods` or Argo app `kyverno` | ☐ |
| C2 | Must | ClusterPolicies **Enforce**: `deny-latest-tag`, `require-image-digest`, `ecr-registry-allowlist` | `kubectl get clusterpolicy` + READY/validation mode | ☐ |
| C3 | Must | Admission **denies** a test Pod with `:latest` (or non-ECR image) | Paste deny message from Topic 07 Step 7.3 | ☐ |
| C4 | Must | External Secrets Operator + ClusterSecretStore **Ready** | `kubectl get clustersecretstore` / ESO pod status | ☐ |
| C5 | Must | Default-deny-style NetworkPolicies applied in `dev`, `stage`, `prod` | `kubectl get networkpolicy -n dev` (and stage/prod) | ☐ |
| C6 | Should | ADR-0007 verify policies (`verify-image-signatures`, `verify-sbom-attestation`) present in **Audit** only | Policy list; do not Enforce until signed path proven | ☐ |
| C7 | Must | No SMTP, AWS keys, or GitLab tokens committed in this repo | gitleaks / pre-commit already green; spot-check MR diff | ☐ |

Setup ref: [07-security-baseline](07-security-baseline.md) · [security](../../security.md).

### Section D — Observability and operability (Topic 08, runbooks)

| ID | Req | Check | Evidence (fill on rebuild) | Done |
|----|-----|-------|------------------------------|------|
| D1 | Must | Monitoring stack Healthy (`monitoring` namespace; Prometheus/Grafana/Loki/Alertmanager pods) | `kubectl -n monitoring get pods` or Argo apps | ☐ |
| D2 | Must | Grafana dashboards UI loads over HTTPS | [08-grafana-dashboards](../../../assets/images/setup/08-grafana-dashboards.png) or fresh crop | ☐ |
| D3 | Must | Minimum runbook set exists and was reviewed: [runbooks index](../../runbooks/README.md), [ingress](../../runbooks/ingress.md), [argo-sync](../../runbooks/argo-sync.md), [kyverno](../../runbooks/kyverno.md), [canary](../../runbooks/canary.md), [operations](../../operations.md) | Index path + reviewer + date (Step 13.2) | ☐ |
| D4 | Must | At least one **Alertmanager** notification delivered (test alert or SMTP proof) | Redacted email header or Grafana/AM UI screenshot — no passwords | ☐ |
| D5 | Should | Boutique `PrometheusRule` loaded (if synced in this build) | `kubectl -n monitoring get prometheusrule` | ☐ |
| D6 | Should | Loki query returns sample pod logs for a Boutique namespace | Grafana Explore note or screenshot | ☐ |

Setup ref: [08-observability](08-observability.md).

### Section E — Production delivery path (Topics 10–12)

Record **one coherent path** for a single digest (or small batch): CI → dev → stage → prod → canary → storefront. Use the same row for all evidence links.

| ID | Req | Check | Evidence (fill on rebuild) | Done |
|----|-----|-------|------------------------------|------|
| E1 | Must | GitLab CI pipeline **passed** with GitLab CI/CD variable `ENABLE_REFERENCE_CI=true` (test → build → scan → sign → sbom → gitops) | Pipeline URL + commit SHA; see [10-gitlab-ci-pipeline-passed](../../../assets/images/setup/10-gitlab-ci-pipeline-passed.png) | ☐ |
| E2 | Must | `gitops_digest_mr` merged: **only** `gitops/envs/dev/values/*.yaml` changed; CI job has **no** kubectl/argocd deploy | MR URL + diff stat | ☐ |
| E3 | Must | Stage **promote** MR merged; stage apps Synced/Healthy; stage storefront HTTPS | MR URL; [11-boutique-stage-homepage](../../../assets/images/setup/11-boutique-stage-homepage.png) or curl | ☐ |
| E4 | Must | Prod **promote** MR merged with **CODEOWNERS** approval on `/gitops/envs/prod/**` | MR URL + approval timestamp (GitLab code-owner approval enabled = design intent) | ☐ |
| E5 | Must | **Manual** Argo CD Sync on prod workload app(s) after prod merge | Sync history screenshot or `argocd app sync` timestamp | ☐ |
| E6 | Must | Frontend **Rollout** on stage: at least one **canary weight** progression observed | `kubectl argo rollouts get rollout frontend -n stage` or plugin/UI crop | ☐ |
| E7 | Must | Frontend **Rollout** on prod exercised after manual sync (canary enabled per Topic 12) | `kubectl -n prod get rollout frontend` or equivalent | ☐ |
| E8 | Must | Prod storefront HTTPS (`boutique…` prod host) | [13-boutique-prod-homepage](../../../assets/images/setup/13-boutique-prod-homepage.png) or curl | ☐ |
| E9 | Should | Abort or **git revert** path documented once (canary rollback or digest revert) | Link to revert MR or [canary.md](../../runbooks/canary.md) steps executed | ☐ |
| E10 | Must | **Path metadata:** operator name/handle, UTC date, cluster id/name (redacted), pointers to E1–E8 evidence | Single paragraph in sign-off or `/tmp/m3-evidence` index | ☐ |

Setup refs: [10-gitlab-ci-digest](10-gitlab-ci-digest.md) · [11-promotion](11-promotion.md) · [12-canary-rollouts](12-canary-rollouts.md) · [deployment](../deployment.md).

### M3 sign-off

Complete after Sections A–E. On **PASS**, cross-check checklist evidence against [implementation plan](../implementation-plan.md) **phases 1–10** (Topics 01–13), record M3 in the sign-off table below, then start [14-teardown](14-teardown.md) **the same day**. Phase **11** (teardown) completes in Topic 14 (Milestone M4).

| Field | Value |
|-------|--------|
| Milestone | M3 — Production path proven |
| Must rows open | _(count Must rows still ☐ — must be 0 for PASS)_ |
| Result | ☐ PASS · ☐ FAIL |
| Signed by | |
| UTC date | |
| Teardown | ☐ Topic 14 started same session · ☐ Scheduled: _(avoid leaving cluster idle)_ |
| Notes | _(open Should gaps, ADR-0007 Audit reminder, cost stop time)_ |

---

## Step 13.1: Walk production readiness checklist

### Goal

Complete [`docs/guides/setup/13-production-readiness.md`](13-production-readiness.md) sections A–D and add evidence notes.

### Why this step is required

Milestone M3 is evidence-based. Any open Must item on the checklist blocks sign-off until you record proof.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"
test -f docs/guides/setup/13-production-readiness.md

# Sample evidence collectors (paste outputs into checklist Evidence column)
kubectl get nodes
kubectl -n argocd get applications | head
kubectl get clusterpolicy
kubectl -n monitoring get pods
curl -I https://boutique.biroltilki.art
curl -I https://stage-boutique.biroltilki.art
curl -I https://dev-boutique.biroltilki.art
grep -R ':latest' gitops/envs || echo "no :latest in env overlays: OK"
```

Open the checklist in your editor. Tick a row only when evidence is recorded.

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Argo CD + Grafana + GitLab |
| Navigation | Confirm apps Healthy; Grafana loads; note recent digest/promote MRs |
| Verification | Paste MR URLs and timestamps into the checklist |

### Expected output

Sections A–D mostly green; any gaps listed explicitly (**zero Must gaps** required for PASS).

### Validation

```bash
grep -qi 'Milestone\|production' docs/guides/setup/13-production-readiness.md
grep -qi 'teardown\|FR-11\|Topic 14' docs/guides/setup/13-production-readiness.md docs/guides/setup/14-teardown.md
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Prod still auto-sync | AppSet misconfig | Fix workload AppSet; re-check A7 |
| Email never proven | Skipped Topic 08 | Complete alerting proof; see runbook |
| `:latest` in Git | Bad MR | Remove; re-promote digests |

### Recovery

Fix the failing area in its Setup topic, then re-check that row.

### Best practices

One evidence line per row beats a vague “works”.

### Security notes

Do not paste SMTP passwords or AWS keys into the checklist.

---

## Step 13.2: Confirm runbooks linked and usable

### Goal

Confirm the minimum runbook set exists and you can reach it from the checklist or runbooks index.

### Why this step is required

Future operators should follow indexed runbooks during incidents instead of reconstructing steps from chat history.

### Commands

```bash
test -f docs/runbooks/README.md
test -f docs/operations.md
test -f docs/runbooks/ingress.md
test -f docs/runbooks/argo-sync.md
test -f docs/runbooks/kyverno.md
test -f docs/runbooks/canary.md

# Spot-check: each names a Setup topic and has triage commands
grep -l 'Quick triage' docs/runbooks/*.md
```

Skim each runbook once. Optionally run a read-only triage command from [ingress.md](../../runbooks/ingress.md) or [argo-sync.md](../../runbooks/argo-sync.md).

### GUI instructions (if applicable)

N/A — docs review.

### Expected output

Checklist D3 evidence = runbooks index path + date reviewed.

### Validation

```bash
wc -l docs/runbooks/ingress.md docs/runbooks/argo-sync.md \
  docs/runbooks/kyverno.md docs/runbooks/canary.md docs/operations.md
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| teardown.md missing | Expected until Topic 14 | Do not block M3; record teardown evidence in Topic 14 |

### Recovery

Restore files from the Topic 13 topic delivery in the repo.

### Best practices

Link runbooks from the GitLab wiki or the project README Ops section.

### Security notes

Runbooks must not tell people to use static AWS keys or deploy to the cluster from CI.

---

## Step 13.3: Capture production path (digest → promote → prod + canary)

### Goal

Fill checklist section E with one full production path: CI digest MR → promote stage → promote prod (CODEOWNERS) → manual sync → canary → storefront OK.

### Why this step is required

Milestone M3 is incomplete if you only verified individual components. Section E must show one coherent production path from CI through canary.

### Commands

```bash
# Adjust app names via: argocd app list | grep -E 'frontend|boutique'
# Evidence pack skeleton:
mkdir -p /tmp/m3-evidence
date -u > /tmp/m3-evidence/timestamp.txt

# After the production path, record:
# - GitLab CI pipeline URL (digest MR to dev)
# - Stage promote MR URL
# - Prod promote MR URL + CODEOWNERS approval
# - argocd app sync <prod-frontend> timestamp
# - kubectl -n stage|prod describe rollout frontend (weights)
# - curl -I https://boutique.biroltilki.art

kubectl -n stage get rollout frontend -o wide | tee /tmp/m3-evidence/stage-rollout.txt
kubectl -n prod get rollout frontend -o wide | tee /tmp/m3-evidence/prod-rollout.txt
curl -I https://boutique.biroltilki.art | tee /tmp/m3-evidence/prod-curl.txt
```

Optional recovery proof: one `git revert` or canary abort + revert ([operations — Rollback](../../operations.md#rollback), [canary.md](../../runbooks/canary.md)).

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | GitLab MRs → Argo CD → browser shop |
| Navigation | Merge digests; SYNC prod; watch Rollout |
| Verification | Shop loads on `boutique.biroltilki.art` |

### Expected output

Section E complete; path owner and date set.

![Online Boutique storefront — `boutique.biroltilki.art` (prod)](../../../assets/images/setup/13-boutique-prod-homepage.png)

### Validation

```bash
grep -qi 'production\|checklist' docs/guides/setup/13-production-readiness.md
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Prod unchanged after MR | Forgot manual sync | [`argo-sync.md`](../../runbooks/argo-sync.md) |
| Canary skipped | Rollout not enabled | Revisit Topic 12 |

### Recovery

Re-run from the last good env. Do not invent kubectl image pins.

### Best practices

Keep evidence files until Topic 14 destroy note is written.

### Security notes

Prod promote still requires `@btilki`; proving the production path does not skip CODEOWNERS.

---

## Step 13.4: M3 sign-off and implementation plan phase map

### Goal

Sign the checklist PASS/FAIL. On PASS, confirm [implementation plan](../implementation-plan.md) **phases 1–10** are covered by Sections A–E evidence, set the M3 sign-off table to **PASS**, and **start Topic 14 immediately**.

### Why this step is required

Sign-off closes Milestone M3 (after implementation-plan phase 10) and triggers mandatory teardown for short-lived reference clusters so cost and attack surface do not linger. Phase **11** / M4 finishes in Topic 14.

### Commands

```bash
# Edit the M3 sign-off table in this file → PASS (zero open Must rows)
# Cross-check: implementation-plan.md phase map phases 1–10 ↔ Topics 01–13
# Phase 11 (teardown) — do not claim complete until Topic 14 evidence is recorded

grep -n 'Phase map\|Milestone' docs/guides/implementation-plan.md | head -20
grep -n 'teardown\|Milestone' docs/guides/setup/13-production-readiness.md docs/guides/setup/14-teardown.md | head -25
```

### GUI instructions (if applicable)

At M3 sign-off: confirm checklist evidence against the phase map, then start teardown.

### Expected output

- Checklist M3 result = **PASS** in the sign-off table (Sections A–E)
- Phases **1–10** of [implementation plan](../implementation-plan.md) evidenced by the checklist
- Operator starts [`14-teardown.md`](14-teardown.md) the same day

### Validation

```bash
test -f docs/guides/implementation-plan.md
grep -q 'Phase map' docs/guides/implementation-plan.md
test -f docs/guides/setup/13-production-readiness.md
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| PASS with open Must | Rushing sign-off | Re-open FAIL; fix; re-sign |
| Cluster left running | Skipped 14 | Cost risk — start teardown now |

### Recovery

If FAIL: list open Must IDs; fix; re-run 13.1–13.3.

### Best practices

Do not schedule “one more feature” between M3 and teardown for this cluster.

### Security notes

Teardown reduces attack surface and spend. Treat it as routine security hygiene.

---

## End-of-topic validation

| Check | Evidence |
|-------|----------|
| Checklist A–E complete | `docs/guides/setup/13-production-readiness.md` |
| Runbooks min set | ingress, argo-sync, kyverno, canary (+ alerting) |
| Production path recorded | Section E |
| Implementation plan phases 1–10 | M3 sign-off PASS; cross-check [phase map](../implementation-plan.md#phase-map--setup-topics) |
| Teardown started | Topic 14 evidence notes in progress |

**Cost check:** The cluster remains billable until destroy finishes. Start **Topic 14 in the same session** when M3 passes.

---

## Troubleshooting matrix

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Doc-only PASS | No live cluster | Complete Topics 01–12 on the cluster first |
| Missing teardown.md | Topic 14 not authored/executed | Topic 14 then execute |
| Checklist drift vs versions | Pin change | Update [pin matrix](../../architecture.md#pin-matrix), `.gitlab-ci.yml`, ApplicationSet pins, module READMEs + re-verify |

---

## What you achieved

- An M3 evidence pack with a signed production readiness checklist
- A minimum operability runbook set for ingress, Argo, Kyverno, and canary flows
- A documented handoff to mandatory teardown in Topic 14

## Next topic

**[14 — Teardown](14-teardown.md)** — run immediately after tests (Milestone M4).