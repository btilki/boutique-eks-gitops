# 09 — Boutique charts

Audience: Implementer  
Estimated time: 3–4 hours  
Prerequisites: [08 — Observability](08-observability.md) complete (M2)  
Creates: Helm charts under `charts/*`; env digest overlays; Argo boutique ApplicationSet; bootstrap ECR digests; `dev-boutique` HTTPS  
Related ADRs: [0001](../../adr/0001-digest-only-gitops.md) · [0004](../../adr/0004-dns-hostname-scheme.md)

---

## Topic goal

Run the Online Boutique storefront on digest-only GitOps for this reference. Add Helm charts, environment overlays, and a one-time ECR image bootstrap so Argo can sync workloads before GitLab CI starts opening digest MRs in Topic 10.

## Why this topic is required

CI updates digests in Git; it does not produce the first runnable images. Every chart must expose `image.repository` and `image.digest`, and ECR must already hold bootstrap digests that Kyverno accepts until Topic 10 adds Sigstore signing on new builds.

## Before you begin

- Topics 06–08 are healthy; ACM ARN is available.
- ECR repos exist from Topic 04, including `redis` (add it to the Terraform list and re-apply `module.ecr` if missing).
- Docker (or `nerdctl` / `podman`) can build or pull images and push to ECR.
- Topic 09 files are on `main`.

**Cost:** You pay for ECR image storage and for the ALB that fronts the `dev-boutique` Ingress.

Idempotent: Re-pushing digests and re-syncing Argo apps is safe. **Production stays on manual sync** throughout this topic.

---

## Step 9.1: Review Helm charts and image contract

### Goal

Check that every chart pins images with `repository` and `digest`. Rendered Pod specs must not use tags.

### Why this step is required

The Kyverno digest policy and ECR allowlist from Topic 07 reject Pods that still reference image tags or registries outside the project.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"

ls charts/
for c in frontend productcatalogservice cartservice checkoutservice \
         currencyservice paymentservice shippingservice redis; do
  echo "== $c =="
  grep -E 'repository:|digest:' "charts/$c/values.yaml"
  helm template "t-$c" "charts/$c" | grep -E 'image:' | head -3
done
```

### GUI instructions (if applicable)

Not needed.

### Expected output

Rendered images look like `…@sha256:aaaa…` (placeholders until Step 9.2).

### Validation

```bash
helm lint charts/frontend charts/cartservice charts/redis
test -f gitops/apps/workload-apps/boutique-applicationset.yaml
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| helm not found | Topic 01 | Install Helm 3.16.x |
| lint fail | Template error | Fix chart; re-run generator/review |

### Recovery

Fix chart YAML. Do not weaken Kyverno.

### Best practices

Set `fullnameOverride` to the service DNS name the frontend env vars expect.

### Security notes

Do not add `:latest` to chart templates.

---

## Step 9.2: Bootstrap ECR digests (one-time)

### Goal

v0.10.6 is not publicly pullable. Build Online Boutique from GitHub, mirror Redis from public ECR, push to project ECR, and record digests for env values.

### Why this step is required

The first Argo sync must pull real digests from ECR before any GitLab pipeline exists. That one-time bootstrap is deliberate for this reference layout.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"
export AWS_REGION=eu-central-1
export ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
export REGISTRY="${ACCOUNT}.dkr.ecr.${AWS_REGION}.amazonaws.com"
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY"

# Ensure redis repo exists (terraform apply if needed)
aws ecr describe-repositories --repository-names boutique-eks-gitops/redis --region "$AWS_REGION" \
  || terraform -chdir=terraform/envs/prod apply -target=module.ecr -auto-approve

# Boutique v0.10.6 is not publicly pullable from Artifact Registry / gcr.
# Build from the GitHub release tag (same approach as Topic 10 CI).
TAG="v0.10.6"
WORKDIR="/tmp/microservices-demo-${TAG}"
PLATFORM="linux/amd64"

if [ ! -d "$WORKDIR/.git" ]; then
  rm -rf "$WORKDIR"
  git clone --depth 1 --branch "$TAG" \
    https://github.com/GoogleCloudPlatform/microservices-demo.git "$WORKDIR"
fi

mkdir -p /tmp/boutique-digests
: > /tmp/boutique-digests/digests.txt

while IFS='|' read -r svc ctx; do
  [ -z "$svc" ] && continue
  dst="${REGISTRY}/boutique-eks-gitops/${svc}"
  docker build --platform "$PLATFORM" -t "${dst}:bootstrap" "${WORKDIR}/${ctx}"
  docker push "${dst}:bootstrap"
  ecr_dig=$(aws ecr describe-images --repository-name "boutique-eks-gitops/${svc}" \
    --image-ids imageTag=bootstrap --region "$AWS_REGION" \
    --query 'imageDetails[0].imageDigest' --output text)
  echo "${svc}=${ecr_dig}" | tee -a /tmp/boutique-digests/digests.txt
done <<'SERVICES'
frontend|src/frontend
productcatalogservice|src/productcatalogservice
cartservice|src/cartservice/src
checkoutservice|src/checkoutservice
currencyservice|src/currencyservice
paymentservice|src/paymentservice
shippingservice|src/shippingservice
SERVICES

docker pull --platform "$PLATFORM" public.ecr.aws/docker/library/redis:7.2-alpine
docker tag public.ecr.aws/docker/library/redis:7.2-alpine "${REGISTRY}/boutique-eks-gitops/redis:bootstrap"
docker push "${REGISTRY}/boutique-eks-gitops/redis:bootstrap"
ecr_dig=$(aws ecr describe-images --repository-name "boutique-eks-gitops/redis" \
  --image-ids imageTag=bootstrap --region "$AWS_REGION" \
  --query 'imageDetails[0].imageDigest' --output text)
echo "redis=${ecr_dig}" | tee -a /tmp/boutique-digests/digests.txt

cat /tmp/boutique-digests/digests.txt
```

**Note:** ECR tag mutability is **IMMUTABLE** in Terraform. You can push the `bootstrap` tag only once. On a re-run, use a new tag (`bootstrap2`) or a digest-only workflow. Aim for one successful bootstrap.

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | AWS Console → ECR |
| Navigation | Repositories → `boutique-eks-gitops/*` |
| Verification | Each repo has an image. Copy the image digest `sha256:…` |

### Expected output

Eight digests listed in `/tmp/boutique-digests/digests.txt`.

### Validation

```bash
wc -l /tmp/boutique-digests/digests.txt
# expect 8
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `TagAlreadyExistsException` | Immutable tag reused | Use new tag name; update describe-images |
| Upstream build fail | Dockerfile / network | Fix context path; retry; use `bootstrap2` if tag immutable |
| Redis repo missing | TF not applied | Apply `module.ecr` |

### Recovery

Do not delete ECR images casually. Push with a new tag and record that digest.

### Best practices

Keep `digests.txt` in a private place for the commit in Step 9.3.

### Security notes

Bootstrap images are not CI-signed yet. Topic 10 adds Sigstore signing for later builds. Kyverno still requires digest and ECR.

---

## Step 9.3: Wire `gitops/envs/dev` digests + Ingress

### Goal

Put account ID, real digests, and the ACM ARN on the frontend Ingress into `gitops/envs/dev/values/*.yaml`.

### Why this step is required

Argo Helm applications take image digests from per-environment value files under `gitops/envs/`, not from chart defaults alone.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"
export ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
export ACM_ARN=$(terraform -chdir=terraform/envs/prod output -raw acm_certificate_arn)

# Replace account + ACM across env values
find gitops/envs -name '*.yaml' -print0 | xargs -0 sed -i '' "s/REPLACE_ACCOUNT/${ACCOUNT}/g"
find gitops/envs -name 'frontend.yaml' -print0 | xargs -0 sed -i '' "s|<ACM_CERTIFICATE_ARN>|${ACM_ARN}|g"
# Linux: sed -i

# Apply digests from Step 9.2 file
while IFS='=' read -r svc dig; do
  for env in dev stage prod; do
    f="gitops/envs/${env}/values/${svc}.yaml"
    # replace digest line
    sed -i '' "s|digest: \".*\"|digest: \"${dig}\"|" "$f"
  done
done < /tmp/boutique-digests/digests.txt

grep -E 'repository:|digest:|certificate-arn|host:' gitops/envs/dev/values/frontend.yaml
```

Commit and push to `main`.

### GUI instructions (if applicable)

Not needed. Commit and open an MR as usual.

### Expected output

Dev frontend values show the real account ID, a real `sha256:…` digest, the ACM ARN, and host `dev-boutique.biroltilki.art`.

### Validation

```bash
! grep -q REPLACE_ACCOUNT gitops/envs/dev/values/*.yaml
! grep -q '<ACM_CERTIFICATE_ARN>' gitops/envs/dev/values/frontend.yaml
! grep -q 'sha256:aaaaaaaa' gitops/envs/dev/values/*.yaml
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Placeholder remains | sed path | Re-run substitutions; verify file paths |

### Recovery

Restore values from Git and re-apply digests carefully.

### Best practices

Use the same digests on stage and prod overlays at first. Topic 11 copies digests on purpose during promotion.

### Security notes

Putting account ID in Git is fine for this reference. Do not commit secrets.

---

## Step 9.4: Confirm stage/prod overlays scaffolded

### Goal

Confirm stage and prod value files exist with the same digest pins and correct hostnames. Prod must not use auto-sync.

### Why this step is required

Promotion merge requests only copy digest fields between environments. Stage and prod overlays, hostnames, and sync policy must already exist before Topic 11.

### Commands

```bash
ls gitops/envs/stage/values gitops/envs/prod/values
grep host: gitops/envs/stage/values/frontend.yaml gitops/envs/prod/values/frontend.yaml
grep autoSync gitops/apps/workload-apps/boutique-applicationset.yaml
```

### GUI instructions (if applicable)

Not needed.

### Expected output

Stage host is `stage-boutique…`. Prod host is `boutique.biroltilki.art`. Prod shows `autoSync: false`.

### Validation

```bash
grep -q 'autoSync: false' gitops/apps/workload-apps/boutique-applicationset.yaml && echo "prod manual: OK"
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Missing values | Incomplete topic files | Restore Topic 09 files |

### Recovery

Re-copy overlays from the Topic 09 files and run digest substitution again.

### Best practices

Leave prod auto-sync off while you are debugging.

### Security notes

Prod must stay on manual sync.

---

## Step 9.5: Argo sync Boutique (dev) and verify HTTPS

### Goal

Sync ApplicationSet apps for `dev` and confirm `https://dev-boutique.biroltilki.art` loads.

### Why this step is required

A storefront that loads over HTTPS proves that charts, Ingress, ACM, and digest pins work together—not only that individual pods are Running.

### Commands

```bash
# Ensure ApplicationSet URL substituted & pushed
kubectl -n argocd get applicationset boutique-workloads
argocd app list --grpc-web | grep -- '-dev'

# Sync redis first, then services, then frontend (or sync all -dev)
for app in redis-dev productcatalogservice-dev currencyservice-dev cartservice-dev \
           paymentservice-dev shippingservice-dev checkoutservice-dev frontend-dev; do
  argocd app sync "$app" --grpc-web || true
done

kubectl -n dev get pods
kubectl -n dev get ingress
dig +short dev-boutique.biroltilki.art
curl -I --max-time 60 https://dev-boutique.biroltilki.art
```

First-time image pulls usually take 2–10 minutes.

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Argo CD UI |
| Navigation | Filter `boutique-env:dev` → SYNC |
| Verification | Apps are Healthy. The browser opens the storefront. |
| Prod | Leave prod OutOfSync until you sync it on purpose. |

### Expected output

Pods are Running in `dev`. HTTPS returns 200 or 302 on `dev-boutique.biroltilki.art`.

![Online Boutique storefront — `dev-boutique.biroltilki.art`](../../../assets/images/setup/09-boutique-dev-homepage.png)

### Validation

```bash
kubectl -n dev get pods --no-headers | awk '{print $3}' | sort | uniq -c
curl -fsS -o /dev/null -w "%{http_code}\n" https://dev-boutique.biroltilki.art
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| ImagePullBackOff | Bad digest / repo | Re-check ECR digest; values repository |
| Kyverno deny | Tag used / wrong registry | Ensure `@sha256` and account ECR host |
| Frontend 5xx | Downstream not ready | Wait for cart/catalog pods; check logs |
| Prod accidentally synced | UI sync | Avoid; ok if only namespaces |

### Recovery

Fix values, hard-refresh the app, and delete failing pods after you fix policy.

### Best practices

Sync `redis-dev` before `cartservice-dev`.

### Security notes

Do not sync prod until Topic 11 promotion, and only when you mean to.

---

## Step 9.6: Topic validation (gate to Topic 10)

### Goal

Confirm the Boutique GitOps path is ready for digest-only CI.

### Why this step is required

Topic 10 assumes Helm charts, ECR images, and environment overlays are already healthy on the cluster so CI can focus on build, scan, sign, and digest MRs.

### Commands

```bash
test -d charts/frontend && test -d charts/redis
kubectl -n dev get deploy,svc,ingress
curl -fsS -o /dev/null -w "%{http_code}\n" https://dev-boutique.biroltilki.art
kubectl -n argocd get applicationset boutique-workloads
```

### GUI instructions (if applicable)

Not needed.

### Expected output

The Step 9.6 checklist is complete.

### Validation

- [ ] Eight charts present (7 services + redis) (9.1)
- [ ] Bootstrap digests in ECR (9.2)
- [ ] `gitops/envs/dev` digests + ACM set (9.3)
- [ ] stage/prod overlays present; prod manual (9.4)
- [ ] `dev-boutique` HTTPS works (9.5)
- [ ] No `:latest` in rendered Boutique pods

### Common problems

Fix partial pod failures before CI. Otherwise CI may promote broken digests.

### Recovery

Stabilize dev first. Start Topic 10 only after dev is healthy.

### Best practices

Note the digest list in your session notes for the first CI comparison.

### Security notes

Bootstrap images remain unsigned until Topic 10 enables cosign in CI. Treat that as a one-time exception for the initial cluster bring-up.

---

## Topic validation (end-to-end)

Topic 09 is done when the Step 9.6 checklist passes.

**Cost check:** The dev ALB and ECR storage accrue charges while the cluster runs. Topic 14 stops those billables when you tear down.

---

## Topic troubleshooting

| Area | Symptom | Action |
|------|---------|--------|
| Helm | Multi-source AppSet error | Confirm `$values/...` paths and GITLAB_REPO_URL |
| Immutable tag | Cannot re-push `bootstrap` | New tag + new digest |
| Kyverno | Blocks redis public ECR | Must use project ECR mirror |
| Frontend | gRPC errors | Confirm service names match `fullnameOverride` |

---

## Next step

**[10 — GitLab CI digests](10-gitlab-ci-digest.md)**.

CI rebuilds, signs, and opens MRs that change only `image.digest` under `gitops/envs/dev/values/`.
