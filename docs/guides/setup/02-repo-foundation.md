# 02 — Repo foundation

Audience: Implementer  
Estimated time: 2–3 hours (authoring is done; your work is verify and commit)  
Prerequisites: [01 — Prerequisites](01-prerequisites.md) complete  
Creates: Repository tree, core ADRs 0001–0005 (0006–0010 added in later topics as accepted decisions/scaffolds), root meta files (CODEOWNERS, gitignore, pre-commit, Makefile), docs/security.md, stub READMEs under `terraform/`, `gitops/`, `charts/`, `tests/`  
Related ADRs: [0001](../../adr/0001-digest-only-gitops.md) · [0002](../../adr/0002-single-cluster-namespaces.md) · [0003](../../adr/0003-tls-acm-alb.md) · [0004](../../adr/0004-dns-hostname-scheme.md) · [0005](../../adr/0005-observability-on-cluster.md)

---

## Topic goal

Establish the control-plane repository spine so Topics 03 and later share a stable layout, pinned versions, recorded decisions, and local lint hooks. This topic does not create AWS resources.

## Why this topic is required

Terraform modules, GitOps manifests, and CI need an agreed directory tree and accepted ADRs before the first `terraform apply`. Skipping foundation work leads to path drift, missing production CODEOWNERS rules, and decisions that exist only in chat.

## Before you begin

- Topic 01 Step 1.12 checklist passed.
- Your working tree is a Git repository with `origin` pointing at GitLab (Topic 01 Steps 1.8–1.10).
- The working tree already contains Topic 02 files; if a path is missing, stop and restore from Git or from the topic delivery in the repository.
- Do not run `terraform apply` in this topic.
- Prefer verifying existing files over recreating them by hand.

This topic is idempotent: re-running validation is safe. Re-create files only when they are missing.

---

## Step 2.1: Verify directory tree

### Goal

Confirm the approved repository layout exists on disk.

### Why this step is required

Later topics write into these paths. Missing directories block GitOps manifests and Terraform modules from landing in the expected locations.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"

for d in \
  terraform/modules terraform/envs/prod \
  gitops/bootstrap gitops/apps gitops/platform \
  gitops/envs/dev gitops/envs/stage gitops/envs/prod \
  charts examples \
  docs/adr docs/runbooks docs/guides/setup \
  tests/helm tests/policy tests/smoke
 do
  test -d "$d" && echo "OK  $d" || echo "MISSING  $d"
done
```

If any path is MISSING, create only the missing directory (do not invent alternate layouts):

```bash
mkdir -p <MISSING_PATH>
# empty dirs need a tracked file:
touch <MISSING_PATH>/.gitkeep
```

### GUI instructions (if applicable)

N/A.

### Expected output

Every listed path prints `OK`.

### Validation

```bash
test -d terraform && test -d gitops && test -d charts && test -d docs/adr && echo "tree: OK"
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Many MISSING | topic files not in working tree | Pull/sync Topic 02 delivery |
| Wrong nested clone | cwd not repo root | `cd` to root with `README.md` |

### Recovery

Restore the tree from Git history or re-copy the Topic 02 delivery. Do not invent a parallel directory layout.

### Best practices

Keep `.gitkeep` in empty directories until real manifests land.

### Security notes

Do not store credentials under these directories, even temporarily.

---

## Step 2.2: Align pin matrix (CI, Terraform, module READMEs)

### Goal

Confirm the pin matrix from Topic 01 matches locked architecture (no silent drift).

### Why this step is required

CI, Terraform, and kubectl minor must stay consistent across topics.

### Commands

```bash
test -f .gitlab-ci.yml
test -f terraform/envs/prod/versions.tf
test -f docs/architecture.md

# CI tool pins (Trivy, cosign, region)
grep -E 'eu-central-1|TRIVY_VERSION: "0\.71|COSIGN_VERSION: "2\.4' .gitlab-ci.yml

# Terraform / EKS pins (not in .gitlab-ci.yml)
grep -E 'required_version|1\.31' terraform/envs/prod/versions.tf terraform/modules/eks/main.tf

# Authoritative index
grep -q '## Pin matrix' docs/architecture.md
```

### GUI instructions (if applicable)

N/A.

### Expected output

Greps succeed across `.gitlab-ci.yml`, Terraform/EKS modules, and `docs/architecture.md` pin matrix (EKS 1.31, Trivy 0.71.0, cosign 2.4.x, Terraform ≥ 1.9; Helm/kubectl checked in Topic 01 Step 1.12).

### Validation

```bash
make docs-check
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `docs-check` fails on versions | File edited incorrectly | Restore from Topic 01 delivery; do not weaken pins without ADR |

### Recovery

Revert `.gitlab-ci.yml`, Terraform version files, and module READMEs to last known good.

### Best practices

Any pin change needs an ADR and a Setup Guide update in the same MR.

### Security notes

Pins reduce supply-chain surprise; do not float to `latest` in CI later.

---

## Step 2.3: Confirm architecture docs

### Goal

Ensure architecture summary and deep docs are present and marked accepted for implementation.

### Why this step is required

Setup topics refer design questions to architecture documentation. Without those files, implementers guess during `terraform apply` and Helm installs.

### Commands

```bash
test -f docs/architecture.md
ls docs/adr/000*.md
```

### GUI instructions (if applicable)

N/A.

### Expected output

[`docs/architecture.md`](../../architecture.md) plus ADRs under [`docs/adr/`](../../adr/0001-digest-only-gitops.md).

### Validation

```bash
grep -q 'eu-central-1' docs/architecture.md
grep -q 'ADR-0004\|hostname\|DNS' docs/architecture.md docs/adr/0004-dns-hostname-scheme.md
echo "architecture: OK"
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Status still “Draft” only | Stale header | Header should read Accepted / implementation-ready (doc update) |

### Recovery

Pull the latest `docs/architecture.md` from the Topic 02 delivery or from `main` on GitLab.

### Best practices

Link ADRs from the architecture index when you review merge requests.

### Security notes

The architecture security section is normative for Topics 07 and 10; treat it as a requirement, not background reading.

---

## Step 2.4: Verify ADRs 0001–0005

### Goal

Confirm accepted ADRs exist for digest-only GitOps, single-cluster namespaces, ACM+ALB TLS, DNS scheme, and on-cluster observability.

### Why this step is required

Locked decisions must be easy to cite in later setup without reopening debate.

### Commands

```bash
ls docs/adr/0001-digest-only-gitops.md \
   docs/adr/0002-single-cluster-namespaces.md \
   docs/adr/0003-tls-acm-alb.md \
   docs/adr/0004-dns-hostname-scheme.md \
   docs/adr/0005-observability-on-cluster.md
```

### GUI instructions (if applicable)

N/A.

### Expected output

All five paths listed.

### Validation

```bash
for id in 0001 0002 0003 0004 0005; do
  grep -q '^- Status: Accepted' docs/adr/${id}-*.md || echo "ADR ${id} not Accepted"
done
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| ADR numbers disagree with old architecture index | Historical proposal list | Trust `docs/adr/*` + ADRs under [`docs/adr/`](../../adr/0001-digest-only-gitops.md); index updated in Topic 02 |

### Recovery

Restore ADR files from the Topic 02 delivery. Do not renumber ADRs without updating every link that references them.

### Best practices

Record new decisions in the next free ADR number under `docs/adr/`. The repository ships **0001–0010**; [0006](../../adr/0006-cosign-signing-mode.md)–[0010](../../adr/0010-edge-waf-and-falco.md) are not part of this topic’s verify list (Topics 06–12 and optional scaffolds).

### Security notes

ADR-0001 forbids CI cluster deploy; enforce that rule during Topic 10 review.

---

## Step 2.5: Verify root meta files

### Goal

Confirm CODEOWNERS, `.gitignore`, `.pre-commit-config.yaml`, and `Makefile` exist and are sane.

### Why this step is required

Prod path ownership, secret exclusion, and lint gates reduce leaks and drift before any cloud resources exist.

### Commands

```bash
test -f CODEOWNERS && grep -q 'gitops/envs/prod' CODEOWNERS
test -f .gitignore && grep -q 'backend.hcl' .gitignore && grep -q '.terraform' .gitignore
test -f .pre-commit-config.yaml
test -f Makefile && grep -q 'docs-check' Makefile
make lint
make docs-check
```

Optional pre-commit install (local only):

```bash
pip install pre-commit
pre-commit install
pre-commit run --all-files
```

### GUI instructions (if applicable)

N/A for file presence. GitLab CODEOWNERS enforcement is configured in Topic 11 (do not block Topic 02).

### Expected output

`make lint` and `make docs-check` print `OK`. CODEOWNERS references `@btilki` on prod path.

### Validation

```bash
grep '@btilki' CODEOWNERS
make docs-check
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `terraform fmt` errors | Unexpected `.tf` with bad format | Run `terraform fmt -recursive terraform` if files exist |
| pre-commit network fail | Sandbox / offline | Skip optional install; Makefile checks remain mandatory |

### Recovery

Restore meta files from the Topic 02 delivery, fix Terraform formatting if needed, and re-run `make docs-check`.

### Best practices

Never weaken `.gitignore` to commit `tfvars` files that contain secrets.

### Security notes

The `detect-private-key` pre-commit hook is a backstop, not a substitute for careful review before commit.

---

## Step 2.6: Verify stub READMEs and docs/security.md

### Goal

Confirm navigational READMEs and security summary exist.

### Why this step is required

Onboarding and merge request review need clear entrypoints before modules and charts are fully populated.

### Commands

```bash
test -f docs/security.md
test -f terraform/README.md
test -f gitops/README.md
test -f charts/README.md
test -f tests/README.md
test -f examples/.gitkeep
```

### GUI instructions (if applicable)

N/A.

### Expected output

All `test` commands succeed (exit 0).

### Validation

```bash
grep -q 'digest' gitops/README.md
grep -q 'frontend' charts/README.md
grep -qi 'IRSA\|OIDC\|Secrets' docs/security.md
echo "stubs: OK"
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Empty charts README | Incomplete delivery | Restore `charts/README.md` from Topic 02 |

### Recovery

Re-copy the stub files from the Topic 02 delivery. Do not delete TODO markers; they point to later setup steps.

### Best practices

Update stub READMEs in the topic that fills each directory (Topics 03–12), not in one-off commits.

### Security notes

`docs/security.md` points at architecture; keep threat claims consistent with ADR-0001 and ADR-0005.

---

## Step 2.7: Topic validation (gate to Topic 03)

### Goal

Prove foundation complete and ready for remote state authoring/apply.

### Why this step is required

Topic 03 writes under `terraform/envs/prod/`. Do not invent a new root layout.

### Commands

```bash
make docs-check
make lint
git status
find terraform gitops charts docs/adr -maxdepth 3 -type f | sort | head -80
```

### GUI instructions (if applicable)

If using GitLab: create a branch/MR containing Topic 02 files if not already on default branch.

| Element | Content |
|---------|---------|
| Platform | GitLab |
| Navigation | Project → **Merge requests** → **New merge request** |
| Permissions | Developer+ to push; Maintainer to merge to default |
| Verification | MR shows ADRs, tree, Makefile; pipeline may be absent until Topic 10 |

### Expected output

- `docs-check: OK` / `lint: OK`
- ADRs 0001–0005 tracked
- No secrets staged (`git status` clean of credentials)

### Validation

Checklist:

- [ ] Directory tree Step 2.1 all OK
- [ ] Pin matrix aligned (`.gitlab-ci.yml`, `versions.tf`, architecture, module READMEs)
- [ ] Architecture docs present
- [ ] ADRs 0001–0005 Accepted
- [ ] CODEOWNERS, gitignore, pre-commit, Makefile present
- [ ] `docs/security.md` + stub READMEs present
- [ ] `make docs-check` passes
- [ ] No AWS resources created in this topic

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Untracked secrets | Accidental credential file | Delete; ensure gitignore; rotate if exposed |

### Recovery

Unstage credential files, rotate any exposed secret, and re-run Step 2.7 validation.

### Best practices

Land Topic 02 as one reviewable merge request before Topic 03 introduces cloud changes.

### Security notes

Confirm that `backend.hcl` and non-example `*.tfvars` files are ignored before any remote state work.

---

## Topic validation (end-to-end)

Topic 02 is complete when Step 2.7 checklist passes and the foundation MR is merged (or confirmed on your working branch for a solo reference).

**Cost check:** Still no EKS, NAT, or ALB from this topic.

---

## Topic troubleshooting

| Area | Symptom | Action |
|------|---------|--------|
| Layout | Files under wrong top-level name | Stop; rename to approved structure in plan §7.13 |
| ADRs | Desire to change TLS or DNS | Open new ADR — do not silently edit 0003/0004 mid-flight |
| Make | `terraform` not installed | Topic 01 incomplete — return to 01 |
| Git | Huge unrelated files | Remove; keep control-plane focused |

---

## Next step

[03 — Terraform remote state](03-remote-state.md)

Do not create S3/DynamoDB until you are ready to execute Topic 03.
