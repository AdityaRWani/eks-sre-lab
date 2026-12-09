# eks-sre-lab

A lab where I provision a Kubernetes platform on AWS with Terraform, run a small service against SLOs, break it on purpose and write up what happened.

**Status:** work in progress (Phase 0). Private until it passes the release checklist.

**What this is not:** production experience, multi-region, or Azure. It is a single-account learning lab, built to prove infrastructure as code, Kubernetes and observability skills that my certifications cover on paper. Built with Claude Code.

## Plan

| Phase | Work |
|---|---|
| 0 | Account hygiene, budget alarms, GitHub OIDC roles, Terraform state bucket (`bootstrap/`) |
| 1 | Network and EKS in Terraform |
| 2 | Small Python app, Helm, ECR, CI pipeline |
| 3 | Prometheus, Grafana, OpenTelemetry, SLOs as code |
| 4 | Failure drills with measured results and post-incident reviews |
| 5 | Write-up, diagram, release checks |

See `docs/PHASE0_CHECKLIST.md` for the current step.

## Cost safety

Budget alarms at USD 10 and USD 25. Run `make down` after every session. Prices change; check the AWS pricing pages.
