# 08 — Observability

Audience: Implementer  
Estimated time: 2–3 hours  
Prerequisites: [07 — Security baseline](07-security-baseline.md) complete (ESO Ready)  
Creates: kube-prometheus-stack (Prometheus, Grafana, Alertmanager), Loki, Grafana Ingress, SMTP via ESO, alerting runbook  
Related ADRs: [0005](../../adr/0005-observability-on-cluster.md) · Runbook: [Observability](../../operations.md#observability)  
Milestone: M2 — Platform complete (with Topics 06–07)

---

## Topic goal

Install the on-cluster observability stack—metrics, logs, dashboards, and email alerts—and confirm that Alertmanager can deliver a test message to your inbox. This topic covers Prometheus, Loki, Grafana, and Alertmanager only; it does not add CloudWatch, PagerDuty, or OTel.

## Why this topic is required

When something breaks in the cluster, you need signals close to the workloads. Milestone M2 requires Grafana on HTTPS and proof that at least one critical test alert reaches your mail inbox end to end.

## Before you begin

- ESO ClusterSecretStore Ready; IRSA working.
- SMTP mailbox and credentials from Topic 01 available.
- ACM ARN and DNS path from Topic 05 working.
- Nodes (`m6i.large` ×3) have headroom — monitoring pods have limits; watch memory.
- Topic 08 changes are on `main` before you sync.

**Cost:** Monitoring adds CPU and memory on your existing nodes. Grafana reuses the shared ALB pattern from earlier topics. There is no separate CloudWatch bill.

**Idempotent:** Re-syncing Helm apps through Argo is safe. After you confirm email delivery, turn off the always-firing test rule so alerts do not keep firing.

---

## Step 8.1: Sync kube-prometheus-stack

### Goal

Install Prometheus, Alertmanager, and Grafana with resource limits via ApplicationSet wave 30.

### Why this step is required

Milestone M2 validation assumes Prometheus is scraping targets, Alertmanager can route notifications, and Grafana is available before you wire SMTP or run alert tests.

### Commands

```bash
cd "$(git rev-parse --show-toplevel)"

export ACM_ARN=$(terraform -chdir=terraform/envs/prod output -raw acm_certificate_arn)

# Substitute non-secret placeholders in values (commit or keep local per policy)
FILE=gitops/platform/monitoring/values-kube-prometheus.yaml
cp "$FILE" /tmp/values-kube-prometheus.yaml
# Edit /tmp or in-place — set ACM, SMTP host/user/from/to (password NOT here)
sed -i '' "s|<ACM_CERTIFICATE_ARN>|${ACM_ARN}|g" "$FILE"
# Manually set: <SMTP_SMARTHOST> <SMTP_FROM> <SMTP_TO> <SMTP_USERNAME>
grep -E 'SMTP_|ACM_' "$FILE"

# Push to main, then:
argocd app sync kube-prometheus-stack --grpc-web
kubectl -n monitoring get pods
kubectl -n monitoring get ingress
```

Expect 5–15 minutes for pods and the Grafana ALB.

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Argo CD UI |
| Navigation | Application kube-prometheus-stack → SYNC if needed |
| Verification | Healthy; pods Ready in `monitoring` |

### Expected output

Prometheus, Alertmanager, Grafana pods Ready; Grafana Ingress ADDRESS present.

### Validation

```bash
kubectl -n monitoring get deploy,sts
kubectl -n monitoring get ingress -o wide
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| OOM / Pending | Node pressure | Lower memory limits temporarily or scale node group |
| Placeholders left | Incomplete sed | Grep for `<` in values file |

### Recovery

Fix the values file, sync the app again, and check events in `monitoring`.

### Best practices

Keep Prometheus retention at 7 days unless you have a storage reason to grow it. Skip large PVCs unless you need longer retention.

### Security notes

Change the Grafana admin password on first login. Do not put that password in Git.

---

## Step 8.2: Sync Loki

### Goal

Install Loki (SingleBinary, 7-day retention intent) for log exploration in Grafana.

### Why this step is required

Having logs in the same Grafana workspace as metrics speeds up incident triage without routing everything through CloudWatch.

### Commands

```bash
argocd app sync loki --grpc-web
kubectl -n monitoring get pods -l app.kubernetes.io/name=loki
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Argo CD UI |
| Navigation | loki → Healthy |
| Verification | Loki pod Ready; Grafana datasource `Loki` configured in values |

### Expected output

Loki Running in `monitoring`.

### Validation

```bash
kubectl -n monitoring get svc | grep loki
kubectl -n monitoring port-forward svc/loki 3100:3100 &
curl -fsS http://127.0.0.1:3100/ready
kill %1
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Chart conflict | Wrong chart version | Pin `6.24.0`; check `helm show chart` |
| Datasource 404 | Service name mismatch | Confirm Grafana `additionalDataSources` URL |

### Recovery

Re-sync the app and align the Grafana datasource URL with `kubectl get svc`.

### Best practices

This setup stores Loki on the pod filesystem without a PVC. Plan for log loss if the Loki pod restarts or is rescheduled.

### Security notes

`auth_enabled: false` is acceptable only on this private cluster network path. Do not copy that setting to an internet-facing cluster.

---

## Step 8.3: Open Grafana UI

### Goal

Reach `https://grafana.boutique.biroltilki.art` over ACM HTTPS.

### Why this step is required

Milestone M2 sign-off expects operators to open Grafana in a browser over valid TLS, not only to curl an Ingress from the CLI.

### Commands

```bash
dig +short grafana.boutique.biroltilki.art
curl -I --max-time 30 https://grafana.boutique.biroltilki.art

# Initial admin password (chart default or secret):
kubectl -n monitoring get secret kube-prometheus-stack-grafana \
  -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Browser |
| Navigation | `https://grafana.boutique.biroltilki.art` |
| Permissions | Network to ALB |
| Verification | Login page; TLS valid; Explore shows Prometheus (+ Loki) |

| Field | Value | Why |
|-------|-------|-----|
| Username | `admin` | Chart default |
| Password | From Grafana secret | Bootstrap |
| After login | Change password | Security |

### Expected output

HTTPS UI loads; Prometheus datasource default works.

![Grafana Dashboards — kube-prometheus-stack mixins available](../../../assets/images/setup/08-grafana-dashboards.png)

### Validation

```bash
curl -fsS -o /dev/null -w "%{http_code}\n" https://grafana.boutique.biroltilki.art
# expect 200 or 302
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| DNS missing | external-dns | Check annotation / Topic 05 |
| Login fail | Wrong secret name | `kubectl -n monitoring get secrets \| grep grafana` |

### Recovery

Fix Ingress or DNS, then restart the Grafana pod if the UI still fails.

### Best practices

Bookmark the Grafana URL. Store the admin password in your team password manager.

### Security notes

Do not publish Grafana without TLS. Add IP allowlisting later if you tighten edge access.

---

## Step 8.4: Configure SMTP via ESO

### Goal

Store SMTP password in AWS Secrets Manager; sync Secret `alertmanager-smtp` into `monitoring`; ensure Alertmanager mounts it.

### Why this step is required

Alert email must not read SMTP passwords from Git. External Secrets Operator and AWS Secrets Manager hold the secret material, consistent with ADR-0005 and docs/security.md.

### Commands

```bash
# Create secret in AWS (password only in SM)
aws secretsmanager create-secret \
  --name boutique-eks-gitops/alertmanager-smtp \
  --region eu-central-1 \
  --secret-string '{"password":"<SMTP_PASSWORD>"}'

# Ensure values file has non-secret SMTP fields set (Step 8.1)
# Sync manifests (ExternalSecret)
argocd app sync monitoring-config --grpc-web

kubectl -n monitoring get externalsecret alertmanager-smtp
kubectl -n monitoring get secret alertmanager-smtp

# Restart Alertmanager to pick up secret if already running
kubectl -n monitoring rollout restart statefulset \
  alertmanager-monitoring-alertmanager
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | AWS Console → Secrets Manager |
| Navigation | Secret `boutique-eks-gitops/alertmanager-smtp` |
| Verification | JSON key `password` present |
| Argo | monitoring-config Synced |

### Expected output

Secret `alertmanager-smtp` with key `password`; Alertmanager pods Ready after restart.

### Validation

```bash
kubectl -n monitoring get secret alertmanager-smtp -o jsonpath='{.data.password}' | wc -c
# expect > 0 (do not print the value)
kubectl -n monitoring logs statefulset/alertmanager-monitoring-alertmanager --tail=50 \
  | grep -iE 'error|smtp|email' || true
```

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| ExternalSecret not Ready | IAM / wrong key name | Align SM name/property; Topic 07 IRSA |
| AM auth failures | Wrong user/pass/smarthost | Fix values + SM; restart AM |

### Recovery

Rotate the password in Secrets Manager, wait for ESO to refresh, then restart Alertmanager.

### Best practices

Use [operations — Observability](../../operations.md#observability) when you troubleshoot alerts after this topic.

### Security notes

Never commit `<SMTP_PASSWORD>` or paste it into Application values.

---

## Step 8.5: Fire test alert and confirm inbox

### Goal

Receive email for `AlertmanagerEmailTest` (always-firing critical test rule).

### Why this step is required

Milestone M2 is not complete until you have proof that Prometheus, Alertmanager, and SMTP routing work together and that a real message lands in the inbox.

### Commands

```bash
# Ensure rule is synced
kubectl -n monitoring get prometheusrule boutique-alerting -o yaml | grep AlertmanagerEmailTest

# Check Prometheus sees the alert firing
kubectl -n monitoring port-forward svc/monitoring-prometheus 9090:9090 &
# Browser: http://127.0.0.1:9090/alerts
# Look for AlertmanagerEmailTest state=firing
```

Wait for email at `<SMTP_TO>` (often 1–5 minutes including `group_wait`).

After success, disable the test rule:

```bash
# Edit gitops/platform/monitoring/manifests/prometheusrule-boutique.yaml
# Change expr from vector(1) to vector(0) OR remove the email-test group
# Commit, push, sync monitoring-config
argocd app sync monitoring-config --grpc-web
```

### GUI instructions (if applicable)

| Element | Content |
|---------|---------|
| Platform | Mail inbox for `<SMTP_TO>` |
| Verification | Message subject contains `AlertmanagerEmailTest` or boutique-eks-gitops |
| Prometheus UI | Alerts page shows firing then inactive after disable |

### Expected output

At least one email received; test rule disabled afterward.

### Validation

Checklist:

- [ ] Email received for test alert
- [ ] Test rule disabled (`vector(0)` or removed)
- [ ] Alertmanager logs show no sustained SMTP errors

### Common problems

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Alert firing, no email | Receiver/route/SMTP | Runbook triage table |
| Spam folder | Provider filtering | Check junk; adjust From domain |

### Recovery

Fix SMTP settings, set the test rule back to `vector(1)` briefly to retry, then disable it again after mail arrives.

### Best practices

Keep a redacted screenshot or email header for the Topic 13 checklist.

### Security notes

Test alert emails can include cluster labels. Treat them as internal-only.

---

## Step 8.6: Topic validation (gate to Topic 09) — Milestone M2

### Goal

Confirm observability stack and email path for M2 sign-off.

### Why this step is required

Topic 09 deploys the Boutique storefront. Finish observability here so you can debug application failures with metrics, logs, and alerts already in place.

### Commands

```bash
kubectl -n monitoring get pods
curl -fsS -o /dev/null -w "%{http_code}\n" https://grafana.boutique.biroltilki.art
kubectl -n monitoring get prometheusrule
test -f docs/operations.md
```

### GUI instructions (if applicable)

Grafana loads; Prometheus + Loki datasources OK.

### Expected output

All checklist items pass.

### Validation

- [ ] kube-prometheus-stack Healthy (8.1)
- [ ] Loki Ready (8.2)
- [ ] Grafana HTTPS OK (8.3)
- [ ] SMTP Secret via ESO (8.4)
- [ ] Test email received; test rule disabled (8.5)
- [ ] Runbook present
- [ ] Topics 06–07 still healthy (Argo + Kyverno + ESO)

Milestone M2: the platform layer is complete—Argo CD, the security baseline, and observability with a working email path.

### Common problems

Nodes run hot after the stack installs. Scale the node group or lower pod limits before Topic 09.

### Recovery

Stabilize monitoring before you sync Boutique charts. Do not place application workloads on nodes that are already under memory pressure.

### Best practices

Record M2 in session notes and cross-check [implementation plan](../implementation-plan.md) **phases 4–6** (Topics 06–08; milestone “Platform complete” after phase 6) before starting Topic 09.

### Security notes

Confirm SMTP passwords never landed in Git (`git log -p -- gitops/platform/monitoring | grep -i password` should only mention paths, not secret values).

---

## Topic validation (end-to-end)

Topic 08 / M2 is complete when Step 8.6 checklist passes.

**Cost check:** Monitoring consumes node memory for as long as the cluster runs. Topic 14 removes those charges when you tear the stack down.

---

## Topic troubleshooting

| Area | Symptom | Action |
|------|---------|--------|
| Grafana | CrashLoop | Raise memory limit; check PVC-less storage |
| AM | `authenticate` errors | SM password / username / smarthost |
| Loki | Grafana Explore empty | Install log agents later if needed; SingleBinary accepts pushes — optional Promtail deferred |
| Rules | Not discovered | Label `release: kube-prometheus-stack` must match chart release |

---

## Next step

**[09 — Boutique charts](09-boutique-charts.md)** (next).

Pin Boutique images to ECR digests, expose `dev-boutique.biroltilki.art`, and replace the `BoutiqueIngressDown` placeholder rule with a real probe once the storefront Ingress is live.
