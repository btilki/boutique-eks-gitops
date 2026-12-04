# Makefile — validation helpers only.
# Does NOT install CLIs, apply Terraform, or deploy to the cluster.
# Setup authority: docs/guides/setup/ (topics 01–14).

.PHONY: help lint docs-check

help:
	@echo "Targets:"
	@echo "  make lint       - terraform fmt -check (when .tf files exist) + doc spines"
	@echo "  make docs-check - verify docs tree, setup 01–14, ADRs, runbooks, key repo files"

lint:
	@echo "==> doc spines"
	@test -f README.md
	@test -f LICENSE
	@test -f docs/architecture.md
	@test -f docs/security.md
	@test -f docs/operations.md
	@test -f docs/guides/getting-started.md
	@test -f docs/guides/deployment.md
	@test -f docs/guides/implementation-plan.md
	@test -f docs/guides/setup/README.md
	@echo "==> terraform fmt -check on *.tf only (skip local *.tfvars)"
	@n=$$(find terraform -name '*.tf' -not -path '*/.terraform/*' 2>/dev/null | wc -l | tr -d ' '); \
	if [ "$$n" -eq 0 ]; then \
		echo "No .tf files — skip fmt"; \
	else \
		find terraform -name '*.tf' -not -path '*/.terraform/*' -exec terraform fmt -check {} \; ; \
	fi
	@echo "lint: OK"

docs-check:
	@echo "==> root + pillars"
	@test -f README.md
	@test -f LICENSE
	@test -f docs/architecture.md
	@test -f docs/security.md
	@test -f docs/operations.md
	@echo "==> guides"
	@test -f docs/guides/getting-started.md
	@test -f docs/guides/deployment.md
	@test -f docs/guides/implementation-plan.md
	@test -f docs/guides/setup/README.md
	@test -f docs/guides/setup/01-prerequisites.md
	@test -f docs/guides/setup/02-repo-foundation.md
	@test -f docs/guides/setup/03-remote-state.md
	@test -f docs/guides/setup/04-network-eks-ecr-iam.md
	@test -f docs/guides/setup/05-ingress-dns-tls.md
	@test -f docs/guides/setup/06-argocd-bootstrap.md
	@test -f docs/guides/setup/07-security-baseline.md
	@test -f docs/guides/setup/08-observability.md
	@test -f docs/guides/setup/09-boutique-charts.md
	@test -f docs/guides/setup/10-gitlab-ci-digest.md
	@test -f docs/guides/setup/11-promotion.md
	@test -f docs/guides/setup/12-canary-rollouts.md
	@test -f docs/guides/setup/13-production-readiness.md
	@test -f docs/guides/setup/14-teardown.md
	@echo "==> ADRs"
	@test -f docs/adr/0001-digest-only-gitops.md
	@test -f docs/adr/0002-single-cluster-namespaces.md
	@test -f docs/adr/0003-tls-acm-alb.md
	@test -f docs/adr/0004-dns-hostname-scheme.md
	@test -f docs/adr/0005-observability-on-cluster.md
	@test -f docs/adr/0006-cosign-signing-mode.md
	@test -f docs/adr/0007-admission-verify-and-sbom.md
	@test -f docs/adr/0008-argocd-appprojects-sso.md
	@test -f docs/adr/0009-canary-analysis-templates.md
	@test -f docs/adr/0010-edge-waf-and-falco.md
	@echo "==> runbooks (lean set)"
	@test -f docs/runbooks/README.md
	@test -f docs/runbooks/argo-sync.md
	@test -f docs/runbooks/ingress.md
	@test -f docs/runbooks/kyverno.md
	@test -f docs/runbooks/canary.md
	@test -f docs/runbooks/teardown.md
	@echo "==> proof assets"
	@test -f assets/images/aws-eks-gitops-platform-architecture.png
	@test -f assets/images/setup/06-argocd-applications-dashboard.png
	@test -f assets/images/setup/08-grafana-dashboards.png
	@test -f assets/images/setup/09-boutique-dev-homepage.png
	@test -f assets/images/setup/10-gitlab-ci-pipeline-passed.png
	@test -f assets/images/setup/11-boutique-stage-homepage.png
	@test -f assets/images/setup/13-boutique-prod-homepage.png
	@echo "==> terraform / gitops / charts / CI gates"
	@test -f terraform/backend.hcl.example
	@test -f terraform/envs/prod/backend.tf
	@test -f terraform/envs/prod/versions.tf
	@test -f terraform/envs/prod/main.tf
	@test -f terraform/modules/network/main.tf
	@test -f terraform/modules/waf/main.tf
	@test -f gitops/bootstrap/root/application.yaml
	@test -f gitops/apps/platform-apps/applicationset.yaml
	@test -f gitops/bootstrap/argocd/hardening/projects/boutique-platform.yaml
	@test -f gitops/bootstrap/argocd/hardening/projects/boutique-workloads.yaml
	@test -f gitops/platform/argo-rollouts/values.yaml
	@test -f gitops/platform/argo-rollouts/analysis/frontend-http-smoke.yaml
	@test -f gitops/platform/falco/values.yaml
	@test -f gitops/platform/kyverno/policies/deny-latest-tag.yaml
	@test -f gitops/platform/kyverno/policies/verify-image-signatures.yaml
	@test -f gitops/platform/kyverno/policies/verify-sbom-attestation.yaml
	@test -f charts/frontend/templates/rollout.yaml
	@test -d charts/frontend
	@test -f examples/smoke-ingress.yaml
	@test -f .gitlab-ci.yml
	@test -f .checkov.yaml
	@test -f .gitleaks.toml
	@test -f tests/policy/unit/kyverno-test.yaml
	@echo "==> content anchors"
	@grep -q 'eu-central-1' .gitlab-ci.yml
	@grep -q '0.71.0' .gitlab-ci.yml
	@grep -q 'CI never deploys\|digest-only' docs/architecture.md
	@grep -q 'docs/guides/setup' README.md
	@echo "docs-check: OK"
