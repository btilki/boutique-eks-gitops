# Runbook — Teardown (ordered destroy)

Audience: Operator  
Setup: Topic 14 · Milestone M4 — clean teardown  
Full steps: [`../guides/setup/14-teardown.md`](../guides/setup/14-teardown.md)  
Notes: [Topic 13](../guides/setup/13-production-readiness.md) / [Topic 14](../guides/setup/14-teardown.md)  
Cost trade-offs: [`../architecture.md#key-trade-offs`](../architecture.md#key-trade-offs)  
Setup index: [`../guides/setup/README.md`](../guides/setup/README.md)

> **When to use:** You have a live reference cluster and must stop cost (after tests or an early abort). The closed reference already completed Milestone M4, so there is nothing to tear down today unless you rebuilt. Numbered steps live in [Topic 14](../guides/setup/14-teardown.md).

## Purpose

Remove all paid reference resources: prune ALBs through GitOps, destroy EKS, VPC, and NAT with Terraform, then optionally remove remote state. **Never destroy the state backend while foundation resources still exist.**

## Order (do not reorder)

```text
0. Stop CI / schedules that recreate load
1. Prune GitOps: workloads → platform → bootstrap (ALBs/TGs/PVCs release)
2. Confirm no stray ALBs / Target Groups / blocking ENIs
3. terraform destroy (terraform/envs/prod)
4. Decide remote state bucket + lock table (last)
5. Orphan audit (EKS, NAT, ELB, EIP, EC2, ECR policy)
6. Record Topic 14 evidence notes; declare reference closed
```

## Hard rules

| Do | Do not |
|----|--------|
| Prune Ingress and apps before `terraform destroy` | Destroy the VPC while ALBs are still attached |
| Destroy foundation before the state backend | Empty or delete the state bucket first |
| Record leftovers you keep on purpose | Delete resources ad hoc outside this runbook |
| Use `eu-central-1` consistently | Assume the cluster is gone without `aws eks list-clusters` |

## 0 — Stop CI churn

```bash
# GitLab: Settings → CI/CD → Schedules → disable any boutique schedules
# Optional: protect main / pause pipelines if a push would rebuild during destroy
```

## 1 — Prune GitOps (ALBs first)

Use the Argo UI or CLI. Remove workloads first so Ingress and ALBs can delete while the API server is still up.

```bash
export AWS_REGION=eu-central-1
CLUSTER=$(terraform -chdir=terraform/envs/prod output -raw cluster_name 2>/dev/null || echo boutique-eks-gitops)
aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER"

# List apps
argocd app list --grpc-web || kubectl -n argocd get applications

# Delete workload apps (ApplicationSet children) — examples:
argocd app list --grpc-web -o name | grep -E -- '-(dev|stage|prod)$' | while read -r a; do
  argocd app delete "$a" --cascade --yes --grpc-web || true
done

# Or delete ApplicationSets so children prune:
kubectl -n argocd delete applicationset boutique-workloads --wait=false || true
kubectl -n argocd delete applicationset platform-apps platform-manifests --wait=false || true
kubectl -n argocd delete applicationset workload-namespaces --wait=false || true

# Wait for Ingress ADDRESS to clear / LoadBalancers to delete (often 3–10 min)
kubectl get ingress -A
```

Remove root and Argo itself last among GitOps:

```bash
kubectl -n argocd delete application root --wait=false 2>/dev/null || true
# If Argo was Helm-installed outside AppSet, uninstall the release after apps are gone
```

## 2 — Pre-destroy AWS edge check

```bash
export AWS_REGION=eu-central-1
VPC_ID=$(terraform -chdir=terraform/envs/prod output -raw vpc_id 2>/dev/null || true)

aws elbv2 describe-load-balancers --region "$AWS_REGION" \
  --query "LoadBalancers[?contains(LoadBalancerName,'k8s-') || contains(LoadBalancerName,'boutique')].[LoadBalancerName,VpcId,State.Code]" \
  --output table

# If VPC_ID known, filter mentally / with jq
aws ec2 describe-nat-gateways --region "$AWS_REGION" \
  --filter Name=vpc-id,Values="${VPC_ID:-none}" \
  --query 'NatGateways[?State!=`deleted`].[NatGatewayId,State]' --output table 2>/dev/null || true
```

If ALBs remain after Ingress delete, remove leftover Target Groups or manually delete ELBv2 resources the controller created, then continue.

## 3 — Terraform destroy foundation

```bash
cd "$(git rev-parse --show-toplevel)/terraform/envs/prod"
test -f ../../backend.hcl
terraform init -backend-config=../../backend.hcl -reconfigure
terraform plan -destroy -out=destroy.tfplan
terraform apply destroy.tfplan
# Expect exit 0. Duration often 15–30+ minutes (EKS + NAT).
```

## 4 — Remote state (last)

Run this only after step 3 succeeds and the orphan audit looks clean enough:

```bash
# Values from your private backend.hcl (never committed)
# TF_STATE_BUCKET=...
# TF_LOCK_TABLE=...

# Option A — keep an empty backend (document in Topic 14 evidence notes)
# Option B — destroy backend:
# aws s3 rm s3://${TF_STATE_BUCKET} --recursive
# aws s3api delete-bucket --bucket "${TF_STATE_BUCKET}" --region eu-central-1
# aws dynamodb delete-table --table-name "${TF_LOCK_TABLE}" --region eu-central-1
```

## 5 — Orphan audit (must pass)

```bash
export AWS_REGION=eu-central-1
aws eks list-clusters --region "$AWS_REGION"   # must NOT list boutique-eks-gitops
aws ec2 describe-instances --region "$AWS_REGION" \
  --filters Name=tag:Name,Values='*boutique*' Name=instance-state-name,Values=running \
  --query 'Reservations[].Instances[].InstanceId' --output text

aws elbv2 describe-load-balancers --region "$AWS_REGION" --query 'LoadBalancers[].LoadBalancerName' --output text
aws ec2 describe-nat-gateways --region "$AWS_REGION" \
  --filter Name=state,Values=available,pending,deleting \
  --query 'NatGateways[].NatGatewayId' --output text

# Optional: empty ECR images or leave repos (storage cost is small) — document your choice
aws ecr describe-repositories --region "$AWS_REGION" \
  --query "repositories[?contains(repositoryName,'boutique-eks-gitops')].repositoryName" --output text
```

## 6 — Sign-off

Record destroy evidence in Topic 14 notes. Mark the rebuild closed once billable resources are gone.

## Related

- Setup guide: [`../guides/setup/14-teardown.md`](../guides/setup/14-teardown.md)
- Early abort: follow the same order from whichever topic created billable resources