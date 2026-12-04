# 14 — Teardown

Audience: Implementer  
Estimated time: 1–2 hours (EKS destroy often 15–30+ minutes)  
Prerequisites: [13 — Production reference checklist](13-production-readiness.md) PASS, or early abort after any billable topic  
Creates / owns: [`docs/runbooks/teardown.md`](../../runbooks/teardown.md); evidence notes in [Topic 13](13-production-readiness.md) / this topic  
Milestone: M4 — Clean teardown  
Related: [cost model](../../architecture.md#key-trade-offs) · [Setup guide](README.md) · [Runbook](../../runbooks/teardown.md)

> This reference environment is already torn down. Topic 14 ran once, and billable AWS resources from that build are gone. Use this topic on the next build after Milestone 3, or when you abort mid-run. For live execution, follow the step order in the [runbook](../../runbooks/teardown.md). Record teardown evidence in this topic and in the Topic 13 sign-off as you work.

---

## Topic goal

Tear down the reference in a fixed order so **no orphan billables** remain: GitOps prune to release ALBs → confirm edge cleanup → `terraform destroy` → optional state backend removal → orphan audit.

## Why this topic is required

FR-11 and the cost guardrail require short-lived references to disappear soon after validation. **Leaving EKS, NAT gateways, and ALBs running** is the largest cost mistake and keeps an unnecessary attack surface in your account.

## Before you begin

- Milestone 3 is done, or you are aborting early (still follow this order from the furthest topic you reached).
- AWS admin credentials; `terraform/backend.hcl` and `terraform/envs/prod/terraform.tfvars` on your machine.
- Argo and kubeconfig work until the cluster is destroyed (keep a terminal open).
- Read [`docs/runbooks/teardown.md`](../../runbooks/teardown.md) once end to end.

This topic deletes the cluster and network. Repository documentation stays in Git; a rebuild starts again at Topic 03 or 04.

**Cost:** The goal is to stop hourly EKS, NAT, and ALB charges. Check Cost Explorer or the next-day bill if you need confirmation.

**Idempotent:** Running destroy again against empty state should plan zero resources. Re-running the orphan audit is safe.

---

## Step 14.1: Stop CI churn and prune GitOps (ALBs gone)

### Goal

Turn off schedules that recreate load. Delete Boutique and platform Ingress paths so AWS load balancers and target groups release **before `terraform destroy`**.

### Why this step is required

If Terraform destroys the VPC while controller-managed ALBs still exist, destroy often fails or leaves orphan ELBv2 load balancers and ENIs that block subnet deletion.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"
export AWS_REGION=eu-central-1
export AWS_DEFAULT_REGION=eu-central-1

# 1) GitLab UI: disable CI Schedules for this project (document in Topic 14 evidence notes)

# 2) Kubeconfig
CLUSTER=$(terraform -chdir=terraform/envs/prod output -raw cluster_name)
aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER"

# 3) Delete workload apps / ApplicationSets (cascade)
kubectl -n argocd get applicationset,applications

# Preferred: delete ApplicationSets (children prune with finalizers)
kubectl -n argocd delete applicationset boutique-workloads --wait=true || true
# Wait until boutique Ingresses disappear
kubectl get ingress -A

# Platform apps that own Ingress (Grafana, Argo UI, etc.)
kubectl -n argocd delete applicationset platform-apps --wait=false || true
kubectl -n argocd delete applicationset platform-manifests --wait=false || true
kubectl -n argocd delete applicationset workload-namespaces --wait=false || true

# Root app-of-apps last among Argo-managed apps
kubectl -n argocd get applications
# Delete remaining Applications if needed:
# kubectl -n argocd delete applications --all --wait=false

# Confirm no shop/platform Ingress left
kubectl get ingress -A
```

Usually 3–15 minutes for ALB deletion after Ingress removal.

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Argo CD UI |
| Navigation | Delete Applications / ApplicationSets; confirm resources pruned |
| Verification | AWS Console → EC2 → Load Balancers — k8s ALBs terminating |

### Expected output

No Boutique, Grafana, or Argo Ingress objects (or only terminating ones). ALB count for this VPC should head to zero.

### Validation

```bash
kubectl get ingress -A
aws elbv2 describe-load-balancers --region "$AWS_REGION" \
  --query 'length(LoadBalancers)' --output text
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Apps stuck Deleting | Finalizer / resource deadlock | Describe Application; clear stuck Ingress/NS carefully |
| ALB remains | Orphan TG / annotation | Delete ELBv2 manually after noting name in Topic 14 evidence notes |
| No kube API | Cluster already half-destroyed | Skip to Step 14.2 AWS-only checks |

### Recovery

Do **not** start `terraform destroy` until you understand the Ingress and ALB situation.

### Best practices

When many apps exist, delete ApplicationSets instead of one-by-one.

### Security notes

You still have cluster-admin until destroy finishes. Treat that window as sensitive.

---

## Step 14.2: Confirm no stray ALBs / TGs / blocking ENIs

### Goal

Check AWS before Terraform destroy so load balancer ENIs do not block the run.

### Why this step is required

Load balancer ENIs that remain attached to subnets are a common reason EKS and VPC destroy runs fail halfway through.

### Commands

```bash
VPC_ID=$(terraform -chdir=terraform/envs/prod output -raw vpc_id)

aws elbv2 describe-load-balancers --region "$AWS_REGION" \
  --query "LoadBalancers[?VpcId=='${VPC_ID}'].[LoadBalancerName,State.Code,Type]" \
  --output table

aws elbv2 describe-target-groups --region "$AWS_REGION" \
  --query "TargetGroups[?VpcId=='${VPC_ID}'].TargetGroupName" --output text

aws ec2 describe-network-interfaces --region "$AWS_REGION" \
  --filters Name=vpc-id,Values="$VPC_ID" \
  --query 'NetworkInterfaces[?Status!=`available`].[NetworkInterfaceId,Description,Status]' \
  --output table
```

If ALBs are still `active`, delete them (and dependent TGs) in the Console or CLI after you confirm they belong to this reference.

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | AWS Console → EC2 → Load Balancers / Target Groups |
| Navigation | Filter by VPC ID from Terraform output |
| Verification | Zero ALBs in this VPC (or documented leftovers) |

### Expected output

Empty ELBv2 list for the reference VPC, or leftovers you document.

### Validation

```bash
# Should print nothing or only non-reference LBs in other VPCs
aws elbv2 describe-load-balancers --region "$AWS_REGION" \
  --query "LoadBalancers[?VpcId=='${VPC_ID}'].LoadBalancerName" --output text
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `dependencyViolation` later | ENI still in use | Wait; delete leftover ALB/TG; retry |
| Wrong VPC | Output stale | Re-init Terraform; re-read `vpc_id` |

### Recovery

Delete ELBv2 manually, wait 2–5 minutes, list ENIs again.

### Best practices

Paste VPC ID and the final ELB list into Topic 14 evidence notes.

### Security notes

Do not delete ALBs in other VPCs or accounts.

---

## Step 14.3: `terraform destroy` foundation

### Goal

Destroy EKS, node groups, NAT, VPC, IAM roles/OIDC, ECR (as coded), ACM resources managed by Terraform, and the rest of the foundation stack.

### Why this step is required

Foundation destroy removes the control plane, worker nodes, and NAT gateways—the main hourly charges in this reference.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)/terraform/envs/prod"

test -f ../../backend.hcl
test -f terraform.tfvars

terraform init -backend-config=../../backend.hcl -reconfigure
terraform plan -destroy -out=destroy.tfplan

# Review plan: eks, nat, vpc, ecr, iam — then:
terraform apply destroy.tfplan
echo "destroy exit: $?"
```

Often 15–40 minutes. **Do not interrupt** apply casually.

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | AWS Console → EKS / VPC |
| Navigation | Watch cluster → Deleting; NAT → deleted |
| Verification | Cluster absent from EKS list |

### Expected output

`Apply complete` or destroy finished with no errored resources (or only manual leftovers you document).

### Validation

```bash
aws eks list-clusters --region "$AWS_REGION"
# Must NOT include boutique-eks-gitops (or your cluster_name)

terraform -chdir=terraform/envs/prod state list 2>/dev/null || echo "state empty or backend unreachable: OK if destroy done"
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Subnet has dependencies | ALB/ENI leftover | Return to 14.2; delete; re-apply destroy |
| IAM/OIDC delete fail | Still attached | Retry; remove leftover OIDC provider manually if needed |
| Timeout | EKS slow | Re-run `terraform apply destroy.tfplan` / `terraform destroy` |

### Recovery

Fix the blocker, then run `terraform destroy` again (safe toward empty).

### Best practices

Keep the `destroy.tfplan` file until Topic 14 evidence notes are signed (local only).

### Security notes

Destroy removes IRSA and CI roles — expected. Rotate any SMTP secrets used for the reference if the mailbox is shared.

---

## Step 14.4: Remote state bucket / lock table (guided, last)

### Goal

Choose whether to keep an empty backend or delete the bucket and DynamoDB table. **Do this only after Step 14.3 succeeds.**

### Why this step is required

The remote state backend is inexpensive but still an account asset. Deleting it before destroy completes can erase the audit trail you need if apply fails partway through.

### Commands

```bash
# Read names from local gitignored file (do not commit):
grep -E 'bucket|dynamodb_table' terraform/backend.hcl

# Option A — RETAIN (recommended if you may rebuild soon)
echo "Retaining TF state backend — document in Topic 14 evidence notes"

# Option B — DELETE (only after orphan audit mostly clean)
# export TF_STATE_BUCKET=...
# export TF_LOCK_TABLE=...
# aws s3 rm "s3://${TF_STATE_BUCKET}" --recursive
# aws s3api delete-bucket --bucket "${TF_STATE_BUCKET}" --region "$AWS_REGION"
# aws dynamodb delete-table --table-name "${TF_LOCK_TABLE}" --region "$AWS_REGION"
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | S3 + DynamoDB consoles |
| Navigation | Confirm bucket empty before delete |
| Verification | Bucket/table gone or retained noted |

### Expected output

Topic 14 evidence notes record Option A or B with resource names.

### Validation

```bash
# If deleted:
# aws s3api head-bucket --bucket "$TF_STATE_BUCKET"  # expect 404
# If retained: head-bucket succeeds
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Bucket not empty | Old state versions | Empty all versions/delete markers, then delete |
| Lock table in use | Destroy still running | Finish 14.3 first |

### Recovery

Leave the backend retained and continue the orphan audit.

### Best practices

Prefer retain for 24–48h after destroy, then delete if unused.

### Security notes

State may hold resource IDs. Treat retained buckets as sensitive.

---

## Step 14.5: Orphan audit

### Goal

Show there is no EKS cluster, no reference NAT, no stray ALBs, and no running node instances. Document choices for ECR, ACM, and Route53.

### Why this step is required

Milestone M4 needs explicit AWS API checks, not only a successful Terraform exit code.

### Commands

```bash
export AWS_REGION=eu-central-1

echo "=== EKS ==="
aws eks list-clusters --region "$AWS_REGION"

echo "=== NAT (available) ==="
aws ec2 describe-nat-gateways --region "$AWS_REGION" \
  --filter Name=state,Values=available \
  --query 'NatGateways[].{Id:NatGatewayId,Vpc:VpcId}' --output table

echo "=== ELBv2 names ==="
aws elbv2 describe-load-balancers --region "$AWS_REGION" \
  --query 'LoadBalancers[].LoadBalancerName' --output text

echo "=== EIP unassociated (review) ==="
aws ec2 describe-addresses --region "$AWS_REGION" \
  --query 'Addresses[?AssociationId==null].[AllocationId,PublicIp]' --output table

echo "=== ECR boutique repos (optional retain) ==="
aws ecr describe-repositories --region "$AWS_REGION" \
  --query "repositories[?contains(repositoryName,'boutique')].[repositoryName]" --output table

echo "=== Route53 boutique records (spot-check) ==="
# ZONE_ID from your notes / prior output — list record names containing boutique
# aws route53 list-resource-record-sets --hosted-zone-id "$ZONE_ID" --query ...
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Billing → Cost Explorer (optional next day) |
| Navigation | Confirm EKS service cost flat after destroy |
| Verification | No ongoing cluster hours |

### Expected output

Cluster gone; NAT and ALB clean for this reference; any leftovers listed with what you will do (delete later or accept).

### Validation

Checklist Topic 14 evidence notes rows all addressed.

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| NAT still available | Wrong VPC / destroy incomplete | Re-run destroy; verify VPC deleted |
| Records left in Route53 | external-dns removed early | Delete A/CNAME records manually |
| ECR repos remain | Terraform retain / failed destroy | `aws ecr delete-repository --force` per repo if desired |

### Recovery

Document leftovers and clear them before Milestone M4 is complete.

### Best practices

Screenshot or paste CLI output into your Topic 14 evidence notes.

### Security notes

Remove unused ACM certs only if nothing else uses them. Do not delete certs for other apps on `biroltilki.art` without checking.

---

## Step 14.6: Topic validation — Milestone M4 sign-off

### Goal

Finish Topic 14 evidence notes and declare the reference closed (bill stopped or residuals documented).

### Why this step is required

This step closes FR-11 and Milestone M4 by recording evidence and confirming billables stopped or residuals are documented.

### Commands

```bash
# Record destroy evidence in this topic (Topic 13 sign-off already closed M3)

grep -n 'teardown\|evidence' docs/guides/setup/14-teardown.md | head -25
grep -n 'Phase 11\|Clean teardown' docs/guides/implementation-plan.md | head -10
```

### GUI instructions (if applicable)

N/A — docs sign-off.

### Expected output

| Check | Result |
|-------|--------|
| `aws eks list-clusters` lacks this cluster | PASS |
| No reference NAT / ALB (or documented) | PASS |
| Nodes terminated | PASS |
| Topic 14 evidence notes complete | PASS |
| Reference closed (billables stopped / residuals documented) | PASS |

### Validation

```bash
aws eks list-clusters --region eu-central-1
test -f docs/runbooks/teardown.md
test -f docs/guides/setup/14-teardown.md
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Soft PASS with orphans | Time pressure | FAIL Milestone M4 until audit clean |

### Recovery

Return to 14.5, fix issues, sign again.

### Best practices

Note destroy UTC timestamp for cost follow-up.

### Security notes

Revoke temporary AWS keys created for the reference if any (prefer SSO/OIDC only).

---

## End-of-topic validation

| Check | Command / evidence |
|-------|-------------------|
| No cluster | `aws eks list-clusters` |
| Destroy OK | Terraform apply destroy exit 0 |
| Runbook followed | No undocumented ad-hoc steps |
| Topic 14 evidence notes | Filled |
| Implementation plan phase 11 | M4 PASS; [phase map](../implementation-plan.md#phase-map--setup-topics) teardown (Topic 14) complete |

**Cost check:** Hourly EKS/NAT/ALB should stop. Spot-check Cost Explorer the next day if you need confirmation.

---

## Troubleshooting matrix

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Destroy blocked on ENI | ALB not gone | Step 14.2 |
| State locked | Stale DynamoDB lock | `force-unlock` only if sure no other apply |
| Accidentally destroyed backend first | Order violated | Stop; inventory orphans manually; do not recreate blindly |

---

## Early abort path

If you stop after Topics 04–12 without completing Milestone M3, **still run Steps 14.1 through 14.6** against whatever resources you created. You may skip the M3 checklist, but you must still complete Topic 14 evidence notes.

---

## What you achieved

- An ordered teardown sequence that avoids orphan billables
- Milestone M4 evidence captured in Topic 14 evidence notes
- A closed reference environment while the Git repository remains for rebuild

## Next

After teardown completes, the reference is closed. A full rebuild starts at [`01-prerequisites.md`](01-prerequisites.md) Step 1.1.