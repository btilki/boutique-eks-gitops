# 10 — GitLab CI digests

Audience: Implementer  
Estimated time: 2–3 hours  
Prerequisites: [09 — Boutique charts](09-boutique-charts.md) complete; Terraform GitLab OIDC role from Topic 04  
Creates: [`.gitlab-ci.yml`](../../../.gitlab-ci.yml), [`.gitlab-ci.yml`](../../../.gitlab-ci.yml) · [architecture](../../architecture.md), [`docs/adr/0006-cosign-signing-mode.md`](../../adr/0006-cosign-signing-mode.md)  
Related ADRs: [0001](../../adr/0001-digest-only-gitops.md) · [0006](../../adr/0006-cosign-signing-mode.md) · later [0007](../../adr/0007-admission-verify-and-sbom.md) (SBOM + admission verify)

---

## Topic goal

Configure GitLab CI to build and push images to ECR through OIDC, fail the pipeline on Trivy CRITICAL findings, sign images with cosign keyless via Sigstore, and open a digest-only merge request for `gitops/envs/dev`. CI never deploys to the cluster.

The pipeline also includes an `sbom` stage ([ADR-0007](../../adr/0007-admission-verify-and-sbom.md)) and CI repo gates in the test stage (see [`.gitlab-ci.yml`](../../../.gitlab-ci.yml)). The intended stage order is `test → build → scan → sign → sbom → gitops`.

## Why this topic is required

This topic implements FR-07 and ADR-0001. CI may change image digests in Git, but it must not hold credentials that could deploy directly to Kubernetes or Argo CD.

## Before you begin

- Topic 04 `gitlab_ci_role_arn` output available.
- Topic 09 charts + ECR repos populated.
- GitLab Maintainer access; permission to manage CI/CD variables.
- Topic 10 files on the default branch.

**Idempotent:** Each pipeline run produces new `ci-<sha>` images and may open a new digest MR; re-running is expected, not harmful.

---

## Step 10.1: Configure GitLab OIDC → AWS IAM

### Goal

GitLab pipelines can assume the Terraform CI role via OIDC (matching audience and subject).

### Why this step is required

When the IAM trust policy does not match GitLab’s issuer, audience, and subject, build jobs cannot assume the CI role or push to ECR.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)/terraform/envs/prod"
terraform output -raw gitlab_ci_role_arn
aws iam get-role --role-name boutique-eks-gitops-gitlab-ci \
  --query 'Role.AssumeRolePolicyDocument' --output json
```

Check that `gitlab_project_path` in `terraform.tfvars` matches GitLab `path_with_namespace` exactly. Re-apply if it does not:

```bash
terraform apply -target=module.iam_gitlab_oidc
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | GitLab |
| Navigation | Project → Settings → CI/CD → JWT / OIDC is automatic for `id_tokens` — no toggle required on gitlab.com for basic OIDC |
| Permissions | Maintainer |
| Verification | Later Step 10.2 succeeds |

| Field (Terraform / IAM) | Value | Why |
|-------------------------|-------|-----|
| Issuer | `https://gitlab.com` (or self-managed URL) | Must match module `gitlab_url` |
| Audience | `https://gitlab.com` | Matches CI `id_tokens.aud` |
| Subject like | `project_path:<group>/<project>:*` | Limits which pipelines can assume role |

GitLab CI/CD variable:

| Element | Content |
|---------|---------|
| Platform | GitLab |
| Navigation | Settings → CI/CD → Variables → Add variable |
| Permissions | Maintainer |

| Key | Value | Flags |
|-----|-------|-------|
| `AWS_ROLE_ARN` | `arn:aws:iam::ACCOUNT:role/boutique-eks-gitops-gitlab-ci` | Protected (optional), not masked if ARN length issues — Masked OK if supported |
| `AWS_DEFAULT_REGION` | `eu-central-1` | Optional (also in `.gitlab-ci.yml`) |

### Expected output

Role trust references federated GitLab OIDC. Variable `AWS_ROLE_ARN` is set in CI/CD.

### Validation

```bash
test -n "$(terraform output -raw gitlab_ci_role_arn)"
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Subject mismatch | Wrong `gitlab_project_path` | Fix tfvars; apply |
| Self-managed GitLab | Different issuer URL | Set `gitlab_url` accordingly |

### Recovery

Update the trust policy. Do not add static access keys.

### Best practices

Keep the CI role ECR-only. Confirm the role policy has no `eks:*` actions.

### Security notes

Do not create `AWS_ACCESS_KEY_ID` or `AWS_SECRET_ACCESS_KEY` CI variables for this pipeline.

---

## Step 10.2: Prove OIDC assume-role / ECR hop

### Goal

Confirm the CI role can reach ECR (pipeline job or local policy check).

### Why this step is required

Proving the OIDC hop early avoids debugging a full seven-service build matrix when the root cause is only IAM trust or ECR permissions.

### Commands

**Option A — pipeline smoke (recommended):** Push Topic 10 files, run a pipeline, and check the `build` job log for `aws sts get-caller-identity`.

**Option B — local check of role policy only:**

```bash
aws iam list-role-policies --role-name boutique-eks-gitops-gitlab-ci
aws iam get-role-policy --role-name boutique-eks-gitops-gitlab-ci --policy-name ecr-push \
  --query 'PolicyDocument.Statement[].Action' --output json
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | GitLab |
| Navigation | Build → Pipelines → latest → build job log |
| Verification | `Arn` of assumed role printed; `docker login` to ECR succeeds |

### Expected output

`get-caller-identity` shows the CI role. `docker login` to ECR succeeds.

### Validation

Build job log shows STS and docker login success (no `AccessDenied`).

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | aud/sub mismatch | Fix IAM trust + `id_tokens.aud` |
| ECR login denied | Missing ecr permissions | Check role policy |

### Recovery

Fix IAM and re-run the pipeline. Do not use access keys instead.

### Best practices

Save the first successful STS output in your run notes (redact the account ID if you must).

### Security notes

Job logs may show account IDs. Treat them as sensitive on public projects.

---

## Step 10.3: Confirm pipeline files and CI settings

### Goal

Confirm `.gitlab-ci.yml`, ``.gitlab-ci.yml` / docs/architecture.md`, and ADR-0006 are on the default branch, and runners support Docker-in-Docker.

### Why this step is required

Missing pipeline files or runners without Docker-in-Docker block build, scan, and sign jobs before the first green pipeline.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"
test -f .gitlab-ci.yml
test -f .gitlab-ci.yml
test -f docs/adr/0006-cosign-signing-mode.md
grep -nE 'kubectl|argocd sync' .gitlab-ci.yml && exit 1 || echo "no cluster deploy commands: OK"
grep -n 'gitops/envs/dev' .gitlab-ci.yml
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | GitLab |
| Navigation | Settings → CI/CD → Runners — ensure shared/instance runners with Docker available |
| Also | Settings → CI/CD → Token Access / job token permissions — allow pushing to this project + creating MRs |
| Verification | Pipeline appears on commit to default branch |

Turn on CI_JOB_TOKEN push and MR API support for your GitLab version (Project → Settings → CI/CD → Job token permissions / Limit access).

### Expected output

Required files exist. No kubectl or argocd deploy commands in CI. Runners are ready.

### Validation

```bash
grep -E 'TRIVY_VERSION: \"0.71.0\"|COSIGN_VERSION: \"2.4' .gitlab-ci.yml
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Job token cannot push | Permissions | Allow project job token write to repo + MR create |
| No DinD | Runner config | Use SaaS runners or enable privileged DinD |

### Recovery

Fix runner and job token settings before Step 10.4.

### Best practices

Protect `main` so digest MRs merge only after review.

### Security notes

Review `.gitlab-ci.yml` in an MR the same way you review production code.

---

## Step 10.4: Run pipeline — Trivy CRITICAL gate

### Goal

Run the pipeline through the scan stage. CRITICAL findings must fail the scan job.

### Why this step is required

Signing and opening a GitOps MR should happen only after images pass a CRITICAL-severity supply-chain scan.

### Commands

```bash
# Trigger: git push to default branch after merging Topic 10 files
# Observe in GitLab UI
```

Optional local Trivy against an ECR image (after build):

```bash
trivy image --severity CRITICAL --exit-code 1 --ignore-unfixed "${IMAGE}"
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | GitLab → Build → Pipelines |
| Navigation | Open pipeline → ensure scan jobs for each SERVICE |
| Verification | All scan jobs green, or fail with CRITICAL listed |

### Expected output

Scan jobs pass, or fail on CRITICAL as expected. Fix the upstream or base image before you continue.

### Validation

All `scan` matrix jobs succeeded for the seven services.

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| CRITICAL fail | Vulnerable upstream | Newer Boutique tag / rebuild strategy; do not `--exit-code 0` |
| Trivy download fail | Network | Retry; mirror binary if needed |

### Recovery

Fix CVEs or pin a patched upstream, then re-run the pipeline.

### Best practices

Keep Trivy at **0.71.0** per `.gitlab-ci.yml` pins / module READMEs.

### Security notes

**Never disable the CRITICAL gate permanently** to “get green.”

---

## Step 10.5: Cosign Sigstore keyless sign

### Goal

Sign jobs finish using `SIGSTORE_ID_TOKEN` (no cosign key variables).

### Why this step is required

ADR-0006 requires keyless cosign signing so signatures bind to the GitLab OIDC identity instead of long-lived private keys in CI variables.

### Commands

```bash
# From pipeline logs: cosign sign --yes $IMAGE succeeds
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | GitLab pipeline → sign jobs |
| Verification | Job green; no `COSIGN_PRIVATE_KEY` variable used |

### Expected output

Each service image is signed through the registry and Rekor flow. No local signing keys.

### Validation

Optional verify (from workstation with cosign 2.4.x):

```bash
# See `.gitlab-ci.yml` / docs/architecture.md verify example — adjust identity regexp to your project
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Fulcio/OIDC error | Missing `SIGSTORE_ID_TOKEN` | Ensure `id_tokens` block on sign job |
| Network blocked | Egress to Sigstore | Allow required endpoints |

### Recovery

Fix the OIDC token setup and re-run sign jobs. Do not move to static keys without a new ADR.

### Best practices

Keep cosign **2.4.x** pinned in the CI variables section.

### Security notes

Keyless signatures bind to GitLab identity. Restrict who can run pipelines on `main`.

---

## Step 10.6: Digest-only MR for `gitops/envs/dev`

### Goal

The gitops job opens an MR that updates only `image.digest` in `gitops/envs/dev/values/*.yaml`.

### Why this step is required

The digest MR is the only CI path toward the cluster: you merge reviewed digest changes, and Argo CD reconciles dev applications from Git.

### Commands

```bash
# After pipeline: note MR URL from gitops_digest_mr job log
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | GitLab → Merge requests |
| Navigation | Open `ci: digest updates for dev (…)` |
| Verification | Diff touches only `gitops/envs/dev/values/*.yaml` digest lines |
| Action | Review → merge |

### Expected output

MR contains digest-only changes. No edits under Terraform, Helm charts, or prod paths.

### Validation

```bash
# Locally after checking out the MR branch:
git diff origin/main... --name-only
# expect only gitops/envs/dev/values/*.yaml
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Push denied | Job token permissions | Step 10.3 token access |
| MR empty | Digests unchanged | New commit SHA / force rebuild |
| Extra files | Script bug | Fail closed — fix CI before merge |

### Recovery

Close a bad MR, fix CI, and re-run the pipeline.

### Best practices

Merge the digest MR and confirm Argo syncs `*-dev` apps.

### Security notes

**CI must never write `gitops/envs/prod/**`.**

---

## Step 10.7: Confirm no cluster deploy from CI

### Goal

Confirm `.gitlab-ci.yml` and job scripts do not deploy to Kubernetes or Argo.

### Why this step is required

This step enforces ADR-0001 by confirming that no job script invokes cluster deploy tools, even as a temporary shortcut.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"
grep -nE 'kubectl|argocd|helm upgrade --install|aws eks update-kubeconfig' .gitlab-ci.yml \
  && echo "FOUND FORBIDDEN" && exit 1 \
  || echo "CI deploy tools: absent OK"
```

### GUI instructions (if applicable)

Read job scripts in a green pipeline. There should be no cluster API calls.

### Expected output

`.gitlab-ci.yml` has no forbidden deploy commands.

### Validation

Checklist item signed off in session notes.

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Someone adds kubectl “temporarily” | Process drift | Reject MR; restore contract |

### Recovery

Revert the CI change immediately.

### Best practices

Link the CI contract in MR templates.

### Security notes

Do not store cluster credentials in CI variables.

---

## Step 10.8: Topic validation (gate to Topic 11)

### Goal

Confirm the digest CI flow works end to end.

### Why this step is required

Topic 11 promotion assumes `dev` already receives fresh digests from merged CI merge requests, not from manual kubectl changes.

### Commands

```bash
test -f .gitlab-ci.yml && test -f .gitlab-ci.yml && test -f docs/adr/0006-cosign-signing-mode.md
```

### GUI instructions (if applicable)

Pipeline green on `main`; digest MR merged; Argo `frontend-dev` (etc.) Healthy on new digests.

### Expected output

All checklist items pass.

![GitLab CI pipeline passed — test → build → scan → sign → sbom → gitops_digest_mr](../../../assets/images/setup/10-gitlab-ci-pipeline-passed.png)

### Validation

- [ ] OIDC role + `AWS_ROLE_ARN` configured (10.1)
- [ ] STS/ECR hop works (10.2)
- [ ] Pipeline files + runner/token OK (10.3)
- [ ] Trivy CRITICAL gate active (10.4)
- [ ] Cosign keyless sign works (10.5)
- [ ] Digest-only MR to `envs/dev` merged (10.6)
- [ ] No kubectl/argocd deploy in CI (10.7)

### Common problems

If Argo does not pick up digests, check Application sync status and Kyverno.

### Recovery

Fix GitOps values and re-sync apps. Do not run `kubectl set image`.

### Best practices

Keep a link to one successful pipeline run for Topic 13.

### Security notes

After any IAM change, confirm the CI role still has no EKS deploy permissions.

---

## Topic validation (end-to-end)

Topic 10 is done when the Step 10.8 checklist is complete.

**Cost check:** ECR storage grows with each `ci-<sha>` tag. The lifecycle policy from Topic 04 retains the last 20 images per repository.

---

## Topic troubleshooting

| Area | Symptom | Action |
|------|---------|--------|
| Matrix artifacts | Missing `digest-*.env` in gitops job | Ensure `needs: sbom` (ADR-0007) and artifacts paths |
| yq | Not found | alpine job installs yq via apk |
| Immutable tag | `ci-SHA` collision | SHA unique per commit |
| Cosign | Rekor failures | Retry; check time sync |

---

## Next step

**[11 — Promotion](11-promotion.md)** (next).

Use human MRs to copy digests `dev → stage → prod`. CODEOWNERS applies on prod.