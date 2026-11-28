# 13 — Production readiness

Audience: Implementer / operator  
Estimated time: 1–2 hours  
Prerequisites: [12 — Canary rollouts](12-canary-rollouts.md) complete (stage + prod canary proven or ready)  
Creates / owns: [`docs/guides/setup/13-production-readiness.md`](13-production-readiness.md), runbooks set under [`docs/runbooks/`](../../runbooks/), ROADMAP status update at sign-off  
Milestone: M3 — Production path proven

---

## Topic goal

Prove the production path end to end and capture evidence: checklist green, runbooks usable, digest → promote → prod manual sync and canary. Then go to **teardown (Topic 14)** immediately.

## Why this topic is required

FR-10 needs operability artifacts and a path you have actually run. Do not mark the cluster done without evidence. **Do not leave billable resources running** after tests (FR-11 / Topic 14).

## Before you begin

- Topics 01–12 complete on the cluster, or you are adding evidence as you finish Topics 01–12.
- Access to GitLab MRs, Argo UI/CLI, cluster `kubectl`, and the inbox used for Alertmanager.
- Topic 13 files on `main` (this guide, checklist, and runbooks).

**Cost:** No new always-on resources. The cluster still costs ~$15–20/day until Topic 14.

**Idempotent:** You can re-walk the checklist safely. Do not mark PASS without evidence.

---

## Step 13.1: Walk production readiness checklist

### Goal

Complete [`docs/guides/setup/13-production-readiness.md`](13-production-readiness.md) sections A–D and add evidence notes.

### Why this step is required

M3 is evidence-based. Unticked Must items block sign-off.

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

On-call work should follow runbooks, not chat history.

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

M3 is not done until the production path is proved, not only separate component checks.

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

Optional recovery proof: one `git revert` or canary abort + revert ([rollback.md](../../operations.md), [canary.md](../../runbooks/canary.md)).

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

## Step 13.4: M3 sign-off and ROADMAP update

### Goal

Sign the checklist PASS/FAIL. On PASS, mark ROADMAP phases 1–10 ✅ and **start Topic 14 immediately**.

### Why this step is required

This closes Milestone M3 and triggers required teardown for short-lived clusters.

### Commands

```bash
# Edit docs/guides/setup/13-production-readiness.md sign-off table → PASS
# Edit README.md phase overview: set Status ✅ for phases 1–10
# Leave phase 11 ⬜ until Topic 14 completes

grep -n 'teardown\|Milestone' docs/guides/setup/13-production-readiness.md docs/guides/setup/14-teardown.md | head -25
```

### GUI instructions (if applicable)

At M3 sign-off: confirm checklist evidence, then start teardown.

### Expected output

- Checklist M3 result = PASS
- `README.md` phases 1–10 ✅; Current focus → Topic 14
- Operator starts [`14-teardown.md`](14-teardown.md) the same day

### Validation

```bash
# After you edit ROADMAP (live step — not done by authoring alone):
# grep -c '| ✅ |' README.md   # expect phases 1–10 updated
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
| ROADMAP 1–10 ✅ | After checklist sign-off |
| Teardown started | Topic 14 evidence notes in progress |

**Cost check:** Cluster still on — **Topic 14 next, same session if possible.**

---

## Troubleshooting matrix

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Doc-only PASS | No live cluster | Complete Topics 01–12 on the cluster first |
| Missing teardown.md | Topic 14 not authored/executed | Topic 14 then execute |
| Checklist drift vs versions | Pin change | Update `.gitlab-ci.yml` pins / module READMEs + re-verify |

---

## What you achieved

- M3 evidence pack and checklist
- Operability runbooks for ingress, Argo, Kyverno, and canary
- Clear handoff to mandatory teardown

## Next topic

**[14 — Teardown](14-teardown.md)** — run immediately after tests (Milestone M4).