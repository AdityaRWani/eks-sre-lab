# eks-sre-lab

A lab where I provision a Kubernetes platform on AWS with Terraform, run a small service against an SLO, break it on purpose and measure what happens: how long the alert takes to fire, how long recovery takes, and whether the page reaches a human.

**Status:** Phases 0 to 3 and drill 1 are done and measured. Sloth (SLOs as code) and OpenTelemetry are planned, not built. See [What is and is not here](#what-is-and-is-not-here).

**What this is not:** production experience, multi-region, or Azure. It is a single-account learning lab, built to practise infrastructure as code, Kubernetes and observability skills that my certifications cover on paper. Built with Claude Code. Every number in this repo comes from a real run, with the date and the source in [`docs/LEARNINGS.md`](docs/LEARNINGS.md).

## Architecture

```mermaid
flowchart LR
  user[curl via kubectl port-forward] --> fe[frontend x2]
  fe --> be[backend x2]
  be --> redis[(Redis)]
  subgraph eks[EKS 1.35, 2 spot nodes, 2 AZs, no NAT]
    fe
    be
    redis
    prom[Prometheus] -. scrapes /metrics via ServiceMonitor .-> fe
    prom -. scrapes /metrics via ServiceMonitor .-> be
    prom --> rule[PrometheusRule: latency SLO burn rate]
    rule --> am[Alertmanager]
    graf[Grafana] --> prom
  end
  am -->|severity=page, SNS publish| sns[SNS topic]
  sns --> mail[email]
  tf[Terraform] --> eks
  tf --> ecr[ECR, immutable tags]
  tf --> sns
  ecr --> eks
```

| Layer | What it is |
|---|---|
| Network | Hand-written Terraform module: one VPC, two public subnets in two AZs, internet gateway, no NAT gateway (the usual hidden cost in small EKS labs) |
| Cluster | EKS 1.35 through the community `terraform-aws-modules/eks` module, one managed node group on spot (t3.medium and t3a.medium, 2 nodes). API endpoint public, limited to my IP |
| Registry | Two ECR repositories with immutable tags and `force_delete`, so a destroy leaves nothing behind |
| App | Three small pieces: a Flask `frontend`, a Flask `backend` and Redis, packaged as a Helm chart (`charts/demo`). Both services expose `/metrics`. Failure switches are Helm values (`failRate`, `extraLatencyMs`, `crashOnStart`) |
| Observability | kube-prometheus-stack (chart 96.11.0) from `charts/observability`, a ServiceMonitor and a PrometheusRule in the demo chart behind `monitoring.enabled`, a Grafana dashboard loaded from a labelled ConfigMap |
| Paging | Alertmanager receiver with `sns_configs` and sigv4 publishes to an SNS topic with an email subscription (`infra/envs/lab/alerting.tf`) |
| State and CI identity | S3 state bucket with versioning and encryption, GitHub OIDC provider and two IAM roles (`bootstrap/`) |

## The SLO

99% of backend requests complete in under 250 ms. The error budget is 1% (0.01). The page fires when the bad-request ratio burns the budget more than 14.4 times too fast on two windows at once (a short window confirms the problem is still happening). The lab uses 1 minute and 5 minute windows so a drill takes minutes; a real service would use 1 hour and 5 minutes. The rule is in `charts/demo/templates/prometheusrule.yaml`, with the local equivalent in `app/alerts.yml`.

## Drill results

Real runs only. Times are measured by polling every 30 seconds, so each is accurate to about 30 seconds.

| Drill | Injected | Time to detect | Time to recover | Page delivered | Write-up |
|---|---|---|---|---|---|
| Monitoring check, 2026-12-26 | 600 ms extra backend latency through `helm upgrade` | about 125 s to firing | about 65 s after the latency was removed | yes, 1 SNS email, 0 failed | [`docs/LEARNINGS.md`](docs/LEARNINGS.md) |
| Drill 1, 2026-12-27: bad deploy, then rollback | 600 ms extra backend latency through `helm upgrade` | 174 s to firing (142 s to pending) | 67 s after `helm rollback` started | yes, 1 SNS email, 0 failed | [`docs/drills/drill-1-bad-deploy-latency.md`](docs/drills/drill-1-bad-deploy-latency.md) |

![Latency SLO dashboard during drill 1: burn rate crosses the 14.4 line, p95 latency rises, then recovers after the rollback](docs/img/drill1-grafana-dashboard.png)

Earlier, before any alert existed, I also ran a bad-config deploy and a crash loop and rolled both back (Phase 2 preview drills in `docs/LEARNINGS.md`). Those had no alert, so they have no time to detect.

The runbook for the alert is [`docs/runbooks/backend-latency-slo.md`](docs/runbooks/backend-latency-slo.md).

## Run it

You need an AWS account, Terraform 1.10 or later, Helm, kubectl, Docker and `make`. Bootstrap once (`bootstrap/`, see `docs/PHASE0_CHECKLIST.md`), then for each session:

```
make up                      # terraform apply: network, EKS, ECR, SNS (about 13 minutes)
aws eks update-kubeconfig --region us-east-1 --name eks-sre-lab
make images                  # build and push both images to ECR (repos are new each session)
make obs-up                  # kube-prometheus-stack, Alertmanager config, dashboard
make demo-monitored ACCOUNT_ID=<account-id> TAG=<tag from make images>
make port-forward-grafana    # and port-forward-prometheus, port-forward-alertmanager
make obs-down && make down   # always, so nothing is left billing
```

If `make down` stalls with a `DependencyViolation` on the node security group or a subnet, look for a leftover network interface named `aws-K8S-...` in the lab VPC (EC2, Network Interfaces). The VPC CNI plugin sometimes leaves one behind after its node terminates. Delete it and run `make down` again.

Set `alert_email` and `api_allowed_cidrs` in a gitignored `infra/envs/lab/terraform.tfvars`. Confirm the SNS subscription email once per session, because the topic is recreated each time.

## Cost safety

Budget alarms at USD 10 and USD 25. A session is about 1 to 2 hours of cluster time and ends with `make down`; after every destroy I query AWS for clusters, instances, VPCs, load balancers, volumes and ECR repositories to confirm nothing is left. I have not yet copied real bills from Cost Explorer into the repo, so there is no dollar figure here. Prices change; check the AWS pricing pages.

## What is and is not here

Here and run on a real cluster:
- Terraform for the network, EKS, ECR and SNS, applied and destroyed several times (52 resources in the lab stack)
- A Helm chart, deployed, upgraded and rolled back
- Prometheus Operator objects, an SLO burn-rate alert, a Grafana dashboard and a working page through SNS

Written but not exercised in my account:
- GitHub Actions: `pr.yml` (fmt, validate, checkov in soft-fail mode, helm lint, docker build, and a read-only OIDC plan job) and `deploy.yml` (manual apply, image push and Helm deploy). The role ARNs and bucket name are repository variables that I have not set, so the plan and deploy jobs have not run against my account.

Planned, not built:
- Sloth (SLOs generated from a spec), OpenTelemetry tracing, drills for crash loop with an alert, error-rate SLO, node loss and a bad Terraform change

Known shortcuts, all deliberate for a lab:
- Alertmanager publishes to SNS using the node role through the instance metadata service. A real setup would use IRSA or EKS Pod Identity so only that pod can publish.
- Public subnets and public node IPs instead of private subnets and a NAT gateway
- Prometheus has no persistent storage and 6 hours of retention
- SLO windows of 1 and 5 minutes instead of 1 hour and 5 minutes
- No TLS, no ingress; the app is reached through `kubectl port-forward`

## Repository layout

```
app/                 Flask frontend and backend, local docker-compose stack, local alert rules and dashboard
bootstrap/           State bucket, GitHub OIDC provider and roles, budgets (applied once)
charts/demo/         Helm chart for the app, ServiceMonitor and PrometheusRule behind monitoring.enabled
charts/observability kube-prometheus-stack values and the Alertmanager template
infra/envs/lab/      The lab stack: network, EKS, ECR, SNS
infra/modules/       network and ecr modules
docs/                LEARNINGS.md (dated log with evidence), drills, runbooks
```

## Licence

MIT.
