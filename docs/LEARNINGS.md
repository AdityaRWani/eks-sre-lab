# Learnings log

A running record of what I learned building eks-sre-lab. Newest entries at the bottom of each phase.
Purpose: raw material for the README, a blog post or interview answers.

Rules for this file
- Write an entry at the end of every work session, even a short one (5 minutes).
- Only record what actually happened. Every number must come from a real run, with the command or console page it came from.
- No account IDs, ARNs, email addresses or keys. Write `<account-id>` instead.
- Mistakes and dead ends are the most useful part. Keep them in.

## Entry template (copy for each session)

### YYYY-MM-DD - Phase N - short title
- **Goal:**
- **What I did:**
- **What I learned:**
- **Surprises and mistakes:** what went wrong, how I found it, how I fixed it
- **Decisions and why:** options considered, what I chose, the trade-off
- **Evidence:** command output, metric, screenshot name (numbers only from real runs)
- **How I would explain it in an interview (2-3 sentences):**
- **Open questions:**

---

## Phase 0 - Account, budgets, state backend, CI identity

### 2026-12-08 to 12-09 - Phase 0 - Scaffolding and bootstrap plan
- **Goal:** get a safe base before any billable resource: cost alarms, remote state, and a CI identity without stored keys.
- **What I did:** wrote the bootstrap Terraform (S3 state bucket, GitHub OIDC provider, two IAM roles, AWS Budgets), a Makefile with guarded `up`/`down`, and a phase checklist. Ran `terraform plan`; it showed 12 to add, 0 to change, 0 to destroy.
- **What I learned:**
  - A bootstrap stack has a chicken-and-egg problem: the state bucket cannot live in the remote state it will hold, so it is created with local state first and the main stack migrates to S3 afterwards.
  - GitHub Actions can assume an AWS role through OIDC with no long-lived keys. The role's trust policy decides who may assume it, via the token's `sub` claim. I split it in two: a plan role with ReadOnlyAccess trusted for pull requests, and an apply role trusted only for the `lab-apply` environment.
  - A saved plan file (`tfplan`) is only valid for the state it was created against. If anything changes, re-plan.
- **Surprises and mistakes:**
  - GitHub's "required reviewers" protection on environments is not available for private repos on my plan. The environment exists and is restricted to `main`, but an approval gate is not possible. Fallback: apply runs only by manual dispatch.
  - `terraform` was installed by winget but was not on the Git Bash PATH. I called it by full path.
  - My existing AWS account already had a $10 monthly budget, so the Terraform would have created a duplicate. Decision pending.
- **Decisions and why:**
  - Used the existing AWS account with a named profile (`iamadmin`) instead of a fresh account: faster, accepted the larger blast radius. The cost is capped by budgets and `make down` discipline.
  - Apply role uses AdministratorAccess, protected only by the environment-based trust. Acceptable for a lab, documented as a known trade-off in `bootstrap/main.tf`. A production version would use a scoped policy.
  - Commit email is GitHub's no-reply address, set per repo, so my real email is not in the public history if the repo is released.
- **Evidence:** plan summary "12 to add, 0 to change, 0 to destroy" (2026-12-09). Bootstrap not yet applied as of 2026-12-10 (`terraform output` empty, no state bucket).
- **How I would explain it in an interview:** I set up cost alarms and keyless CI before creating anything billable. CI assumes a role through OIDC, with read-only access on pull requests and admin only through a protected environment. The known weakness is the broad apply role, which I accepted for a lab and documented.
- **Decision (2026-12-10):** keep the project's own $10 and $25 budgets even though the account already has a $10 budget. Everything the project creates stays separate, budgets and alarms included, so the whole lab can be removed with one `terraform destroy` and its cost is easy to attribute.
- **Open questions:** is a manual-dispatch apply an acceptable substitute for an approval gate?

### 2026-12-10 - Phase 0 - Bootstrap applied and verified
- **Goal:** create the state bucket, CI identity and budget alarms, then prove they are what I intended.
- **What I did:** re-ran `terraform plan` (still 12 to add, 0 to change, 0 to destroy, so the day-old plan was not stale), applied it, then checked each resource with the AWS CLI instead of trusting the apply output.
- **What I learned:**
  - Verifying with an independent read (`aws s3api get-bucket-versioning`, `aws iam get-role`) catches mistakes that "apply complete" does not. The checks confirmed: versioning on, AES256 encryption, all four public-access blocks on, apply role trusted only for `repo:AdityaRWani/eks-sre-lab:environment:lab-apply`, plan role trusted only for `...:pull_request`, both with audience `sts.amazonaws.com`.
  - Naming the project's budgets `eks-sre-lab-<n>-usd` keeps them separate from the account's older budgets, so the lab's cost alarms can be removed with the lab.
- **Surprises and mistakes:** none this session.
- **Decisions and why:** kept the project's own $10 and $25 budgets even though a $10 budget already existed in the account. Separation matters more than the small duplication: one `terraform destroy` removes everything the lab created.
- **Evidence:** read-only AWS CLI checks on 2026-12-10; no EC2 instances in us-east-1 after apply, so nothing billable is running.
- **How I would explain it in an interview:** I did not stop at "apply succeeded". I read back the bucket settings and the role trust conditions to confirm that only pull requests can assume the read-only role and only the protected environment can assume the admin one.
- **Open questions:** none.

---

## Phase 1 - Network and EKS in Terraform

### 2026-12-12 - Phase 1 - Network and EKS written, plan reviewed (not applied)
- **Goal:** describe the VPC and EKS cluster as code and read the plan before creating anything billable.
- **What I did:** wrote a small hand-made `network` module (VPC, internet gateway, two public subnets in two AZs, one route table, no NAT) and used the community `terraform-aws-modules/eks` module for the control plane and a spot managed node group (t3.medium and t3a.medium, 2 nodes). Moved the lab stack onto the S3 backend with the bucket passed at `init` time. Ran `terraform validate` and `terraform plan`.
- **What I learned:**
  - A NAT gateway is the usual hidden cost in small EKS labs. Public subnets plus security groups avoid it, at the price of nodes having public IPs. Fine for a lab, not a production pattern.
  - EKS access entries replace the old `aws-auth` ConfigMap: `enable_cluster_creator_admin_permissions` gives the identity running Terraform cluster-admin without editing a ConfigMap.
  - Backend blocks cannot use variables, so the bucket name (which contains the account ID) is supplied with `-backend-config` and never committed.
- **Surprises and mistakes:** my default Kubernetes version, 1.33, turned out to be in **extended support**, which EKS bills at a higher control-plane rate. I found it by asking `aws eks describe-cluster-versions` instead of trusting my memory, and switched the default to 1.35 (standard support until 2027-03).
- **Decisions and why:** hand-wrote the network (small, worth understanding) but used the community module for EKS (large, IAM-heavy); API endpoint is public with an `api_allowed_cidrs` variable to narrow it to my own IP.
- **Evidence:** `terraform validate` passed; `terraform plan` on 2026-12-12: 43 to add, 0 to change, 0 to destroy. Nothing applied; no billable resource exists.
- **How I would explain it in an interview:** I kept the network deliberately cheap and said why, and I checked the EKS version's support status against the AWS API before planning, because extended-support versions cost more per hour.
- **Open questions:** apply now, or first narrow `api_allowed_cidrs` to my IP? What does one hour of this stack really cost (record in the cost log after the first apply)?

### 2026-12-12 - Phase 1 - First apply and kubectl access
- **Goal:** create the network and EKS cluster, narrow the API to my own IP, and reach the cluster with kubectl.
- **What I did:** set `api_allowed_cidrs` to my public IP (/32) in a gitignored `terraform.tfvars`, saved a plan (`-out`), then applied that exact plan file. Ran `aws eks update-kubeconfig` and checked nodes, system pods and my identity.
- **What I learned:**
  - Applying a saved plan guarantees that what I reviewed is what gets created.
  - EKS maps my IAM user to cluster-admin through the access entry, so `kubectl auth whoami` shows an IAM user ARN with no aws-auth ConfigMap involved.
  - The two spot nodes landed in different AZs (us-east-1a and us-east-1b), which is what later node-loss drills need.
- **Surprises and mistakes:** `kubectl auth whoami` prints the access key ID of the calling user. It is not a secret key, but I redacted it and the account ID before noting evidence here.
- **Decisions and why:** narrowed the public API endpoint to my IP rather than leaving it open. If my IP changes (home network), kubectl will time out and I must update the variable and re-apply.
- **Evidence:** `terraform apply` 2026-12-12 22:27:30Z to 22:41:45Z (14 min 15 s): "Apply complete! Resources: 43 added, 0 changed, 0 destroyed". Node group creation took 1m58s. `kubectl get nodes`: 2 nodes Ready, v1.35.11, capacity type SPOT, zones us-east-1a and us-east-1b. `kubectl get pods -A`: coredns x2, aws-node x2, kube-proxy x2 all Running.
- **How I would explain it in an interview:** I restricted the Kubernetes API to my own address, applied a reviewed plan file, and proved access with kubectl, checking that the nodes were spot and spread across two zones.
- **Open questions:** real cost of this session (check Cost Explorer tomorrow, tag Project=eks-sre-lab); destroy time still to be measured.

### 2026-12-12 - Phase 1 - First teardown
- **Goal:** destroy everything the lab created and prove nothing is left billing.
- **What I did:** `terraform destroy` on the lab stack, then read back with the AWS CLI: EKS clusters, running EC2 instances, tagged VPCs, the cluster log group and KMS aliases.
- **What I learned:** teardown took about as long as the apply, mostly the control plane and node group. Because nothing created a load balancer or volume from inside Kubernetes, Terraform could remove the VPC without leftover dependencies. A later phase that installs a Service of type LoadBalancer must delete it before `make down`, or the VPC delete will hang.
- **Surprises and mistakes:** my first log-group check failed with a validation error: Git Bash rewrote the `/aws/...` argument into a Windows path. Fixed with `MSYS_NO_PATHCONV=1`.
- **Evidence:** destroy 2026-12-12 22:55:57Z to 23:07:49Z (11 min 52 s): "Destroy complete! Resources: 43 destroyed". Afterwards no EKS cluster, no running instances and no tagged VPC. The stack was up about 28 minutes (apply start 22:27:30Z to destroy end 23:07:49Z, about 40 minutes of wall clock including checks).
- **How I would explain it in an interview:** I measured apply and destroy times, and after destroying I queried AWS directly instead of trusting Terraform's output.
- **Open questions:** the real session cost from Cost Explorer (lags about a day).

## Phase 2 - App, Helm, ECR, CI pipeline

### 2026-12-12 - Phase 2 - App, chart, ECR module and workflows written (not yet deployed)
- **Goal:** have everything needed to deploy the demo app, so the next `make up` can go straight to a real deploy.
- **What I did:** wrote a two-service Flask app plus Redis with Prometheus metrics and three failure switches (`FAIL_RATE`, `EXTRA_LATENCY_MS`, `CRASH_ON_START`), tested it with docker compose, wrote a Helm chart, an ECR Terraform module (immutable tags, scan on push, keep last 10 images) and two GitHub Actions workflows (PR checks with a read-only plan; manual deploy through the protected environment).
- **What I learned:**
  - gunicorn with several workers keeps separate Prometheus counters per worker, so `/metrics` would return different totals on each scrape. One worker with threads gives correct counters. This matters because the SLOs are computed from these counters.
  - gunicorn restarts a worker that crashes at import, so the container stays "Up" and Kubernetes would never see a crash loop. `--preload` loads the app in the master, so a bad start exits the whole container with code 1, which is the behaviour the crash-loop drill needs.
  - The CI apply role needs its own EKS access entry, otherwise `helm` and `kubectl` from CI fail even though Terraform succeeded.
  - The read-only plan role cannot write the S3 lock file, so the PR plan uses `-lock=false`.
- **Surprises and mistakes:**
  - My first failure-injection test left the backend stopped; I redid it by passing the switches through compose environment variables.
  - `pip freeze` writes `prometheus_client` with an underscore, so my name filter dropped it from the pinned requirements; caught by reading the output.
  - A workflow step name contained a colon, which is invalid YAML and would have made GitHub reject the workflow. A local YAML parse caught it before pushing.
- **Decisions and why:** CI deploys with the cluster API open to all IPs because runner addresses change; my local runs keep the /32 allow-list. Accepted for a lab, and documented here. ECR lives in the lab stack so `make down` removes it; the cost is rebuilding and pushing images each session.
- **Evidence:** local requests returned 200 normally, 500 with `FAIL_RATE=1`, 0.63 s with `EXTRA_LATENCY_MS=600`, and the backend container exited with code 1 under `CRASH_ON_START=true`. `helm lint`: 0 failed. `terraform plan` with ECR and CI access: 49 to add, 0 to change, 0 to destroy. Nothing applied this part.
- **How I would explain it in an interview:** I built the failure modes into the app so drills are config changes, and I tested each one locally first. Testing found two bugs that would have broken the drills: per-worker metrics and a crash that never reached Kubernetes.
- **Open questions:** does the CI plan run cleanly with the read-only role on a real pull request? What does `make up` plus a deploy cost for one session?

### 2026-12-13 - Phase 2 - First real deploy of the app
- **Goal:** prove the whole chain works on a real cluster: Terraform, ECR, image push, Helm, request through to Redis.
- **What I did:** applied the saved plan (49 resources), logged in to ECR, built both images and pushed them tagged with the git commit, ran `helm upgrade --install --wait`, then tested through `kubectl port-forward` so no load balancer was created.
- **What I learned:**
  - Terraform created the ECR repositories in the same apply as the cluster, so the registry existed before I needed it.
  - `--wait` makes Helm return only when pods pass their readiness probes, so "install complete" means the pods were healthy, not just submitted.
  - The scheduler spread each service across both nodes (one pod per zone) without being asked, which the later node-loss drill can use.
- **Surprises and mistakes:** `describe-images` showed extra untagged entries next to each tagged image. They are Docker's build attestation records, not leaked images.
- **Decisions and why:** tested through `port-forward` instead of a load balancer, because a Service of type LoadBalancer costs money and has to be removed before `make down`.
- **Evidence:** apply 2026-12-13 16:04:05Z to 16:18:39Z (14 min 34 s), 49 added, 0 destroyed. Images pushed with tag 354ba0f43b35. Helm release `demo` revision 1, 5 pods Running, 0 restarts, spread over the two nodes. Three requests through the frontend returned reads 1, 2, 3, and the frontend counter showed `status="200"` 3.0.
- **How I would explain it in an interview:** I deployed through a pipeline I could describe end to end, and I verified it by sending real requests and reading the metric, not just by seeing pods Running.
- **Open questions:** the real cost of a session with the app running; whether the CI deploy workflow works end to end (repo variables not set yet).

### 2026-12-13 - Phase 2 - Preview drill: bad config through helm, then rollback
- **Goal:** try the bad-deploy drill by hand once, before the observability stack exists, to see what Kubernetes does and does not notice.
- **What I did:** sent 40 requests as a baseline, ran `helm upgrade --reuse-values --set backend.failRate=0.3`, sent 200 requests, then `helm rollback demo 1` and sent 40 more. Requests went through a `kubectl port-forward` to the frontend.
- **What I learned:**
  - Every pod stayed `1/1 Running` with 0 restarts while about 29% of real requests failed. The probes only call `/healthz`, so they cannot see partial failure. Measuring real requests (SLOs) is what catches this.
  - `helm rollback` creates a new revision (3) with revision 1's settings. History is kept, nothing is deleted.
  - At 30% errors against a 0.5% allowed error rate, the error budget burns about 60 times faster than allowed. That ratio is the burn rate the fast-burn alert will use.
- **Surprises and mistakes:** a few HTTP 502 responses (the frontend's "backend unreachable" case) appeared around the upgrade and the rollback, not the injected 500. Probable cause: old backend pods still receiving traffic while terminating. Not yet verified.
- **Decisions and why:** used `--reuse-values` so the upgrade changed only the one value and kept the registry and image tag.
- **Evidence:** baseline 40/40 HTTP 200. After upgrade (9 s): 140 x 200, 58 x 500, 2 x 502 out of 200 (29% injected errors). Rollback took 8 s. After rollback: 39 x 200, 1 x 502 out of 40. Not yet a formal drill: no alert existed, so time to detect is undefined here.
- **How I would explain it in an interview:** Kubernetes reported a healthy service while a third of requests failed, because health probes and user-facing errors are different signals. That is why I am building SLO alerts from real request metrics.
- **Open questions:** where do the 502s come from (terminating pods, missing preStop or readiness gap)? Does a PodDisruptionBudget or a graceful-shutdown setting remove them?

### 2026-12-13 - Phase 2 - Preview drill: crash loop and rollback
- **Goal:** see what a rolling update does when the new version cannot start, and practice the diagnose-then-rollback loop.
- **What I did:** `helm upgrade --reuse-values --set backend.crashOnStart=true` (no `--wait`), watched `kubectl get pods`, read the dead container's output with `kubectl logs <pod> --previous`, then `helm rollback demo 3 --wait`.
- **What I learned:**
  - Without `--wait`, Helm printed "Upgrade complete" and STATUS deployed within seconds even though the new pod never started. Helm "deployed" only means the change was accepted by Kubernetes.
  - The rolling update created one new pod and kept both old backend pods Running, because a Deployment does not remove old pods until the new one is ready. A crash on start stalls the rollout instead of taking the service down.
  - `kubectl logs deploy/backend` can pick a healthy old pod. Use the crashing pod's name with `--previous` to read the run that died.
  - The rollback re-activated the old ReplicaSet, so the two original backend pods were never restarted.
- **Surprises and mistakes:** my first helm command failed twice: the binary was not on the Git Bash path, and I omitted the release name and chart path.
- **Decisions and why:** left out `--wait` on the bad upgrade on purpose, so I could watch the stall instead of waiting for a 5 minute timeout.
- **Evidence:** after the upgrade (revision 4): 2 old backend pods 1/1 Running, 1 new pod CrashLoopBackOff with 4 restarts after about 2 minutes. Log line: `backend: CRASH_ON_START is set, exiting`. After rollback (revision 5, to revision 3): 2 backend pods Running, 0 restarts, same pod names and age as before the upgrade. No traffic was measured during this drill, so user impact is not measured.
- **How I would explain it in an interview:** a crash on start is caught by Kubernetes's readiness gate, so the old version keeps serving; a logic error such as a 30% error rate is not. The first needs a rollback you notice, the second needs SLO alerts to notice at all.
- **Open questions:** how do I alert on a stalled rollout (for example a Deployment with unavailable replicas for more than a few minutes)?

### 2026-12-13 - Phase 2 - Second teardown
- **Goal:** remove the lab after the deploy and drills, and confirm nothing is left billing.
- **What I did:** checked there were no LoadBalancer services or volumes, ran `terraform destroy`, then queried AWS for clusters, instances, VPCs, ECR repositories, log groups and KMS aliases.
- **What I learned:** because the app was reached through `port-forward` and nothing created a load balancer or volume, the destroy ran straight through with no dependency problems. ECR repositories with `force_delete` were removed together with their images, so every new session needs a rebuild and push.
- **Surprises and mistakes:** none this time.
- **Decisions and why:** tore down instead of leaving the cluster up for Phase 3, which needs hours of focused work.
- **Evidence:** destroy 2026-12-13 16:37:18Z to 16:49:04Z (11 min 46 s): "Destroy complete! Resources: 49 destroyed". Afterwards no EKS cluster, no running instances, no tagged VPC, no ECR repositories, no log group, no KMS alias. Stack was up from 16:04:05Z (apply start) to 16:49:04Z (destroy end), about 45 minutes.
- **How I would explain it in an interview:** I measured apply and destroy times and verified the account afterwards by querying AWS, not by trusting Terraform's output.
- **Open questions:** real cost of the session from Cost Explorer (tag Project=eks-sre-lab; lags about a day).

## Phase 3 - Observability and SLOs

### 2026-12-26 - Phase 3 - Piece 5: Prometheus on the cluster, SNS paging, first monitored drill
- **Goal:** run the same SLO alert as the local setup on the real cluster, with kube-prometheus-stack, a ServiceMonitor and PrometheusRule from the demo chart, and a page that reaches my inbox through SNS.
- **What I did:**
  - Part A (no cost): added `servicemonitor.yaml` and `prometheusrule.yaml` to the demo chart behind `monitoring.enabled` (off by default). `helm lint` and `helm template` checked them.
  - Part B: wrote `charts/observability/values.yaml` (kube-prometheus-stack sized for two small spot nodes), an Alertmanager config with an `sns_configs` receiver, `infra/envs/lab/alerting.tf` (SNS topic, email subscription, publish permission for the node role) and Makefile targets (`obs-up`, `dashboard`, `demo-monitored`, port-forwards, `obs-down`).
  - Session: `terraform apply`, rebuild and push both images, `make obs-up`, `make demo-monitored`, an in-cluster load generator, then `helm upgrade --reuse-values --set backend.extraLatencyMs=600`, watched the alert, set latency back to 0, checked Grafana, `make obs-down`, `terraform destroy`.
- **What I learned:**
  - A ServiceMonitor is a Kubernetes object that tells the Prometheus Operator which Services to scrape, so new pods are found by label instead of by an edited target list. Prometheus only picks it up if the object's labels match what the Prometheus instance selects (the `release` label), or if `*NilUsesHelmValues` is set to false.
  - The same alert rule as in `app/alerts.yml` worked unchanged as a PrometheusRule. Alertmanager routing by `severity="page"` worked unchanged too.
  - Alertmanager can publish to SNS with `sns_configs` and `sigv4`. In this lab it used the node role through the instance metadata service. That is a shortcut: a real setup should use IRSA or Pod Identity so only the Alertmanager pod can publish.
  - ECR repositories are destroyed with the cluster (`force_delete`), so every new session needs a rebuild and push before the demo can start.
- **Surprises and mistakes:**
  - Docker Desktop was not running, so I could not build. Starting it also started Docker Desktop's own Kubernetes, which switched my kubectl context to `docker-desktop`. I switched it back before deploying anything. Check `kubectl config current-context` before every helm or kubectl command.
  - `docker build` did not load images into the local store, so the push failed with "tag does not exist". `docker buildx build --push` worked. The Dockerfiles need `app/` as the build context, not `app/frontend`.
  - The Grafana container was OOMKilled at the chart's 256Mi limit when I opened the dashboard, then went into CrashLoopBackOff (likely the same cause while loading its bundled plugins; I did not confirm it for the second crash). Raising the limit to 512Mi and re-running `helm upgrade` fixed it. Prometheus data survived because its pod was not touched.
  - My first `make port-forward-grafana` failed because I ran it in the wrong folder (no Makefile there).
- **Decisions and why:** Sloth and OpenTelemetry are left for later parts so one failure shows at a time. Used `terraform apply` of a saved plan and the lab shortcut for SNS permissions, to keep Part B small.
- **Evidence (all 2026-12-26, UTC):**
  - Apply 16:11:30 to 16:24:47 (13 min 17 s). Destroy 17:40:28 to 17:52:19 (11 min 51 s), "Destroy complete! Resources: 52 destroyed" (49 earlier plus the SNS topic, subscription and policy). Afterwards AWS queries showed no cluster, instance, tagged VPC, ECR repository, SNS topic, load balancer or loose volume.
  - kube-prometheus-stack chart version 96.11.0 (not pinned). All pods fit on the two nodes. 4 of 4 demo pods reported `up` in Prometheus.
  - Baseline before the drill: bad ratio 0 at about 4.6 requests per second (in-cluster load generator).
  - Drill: latency injected at 17:02:21. `BackendLatencyFastBurn` was pending at the 17:03:55 poll (about 90 s) and firing at the 17:04:26 poll (about 125 s). Polling every 30 s, so these are accurate to about 30 s. The rule needs both the 1 minute and 5 minute windows above 14.4x and `for: 30s`.
  - Recovery: latency removed at 17:06:46. Alert no longer firing at the 17:07:51 poll (about 65 s), bad ratio 0 at 17:08:22.
  - Alertmanager counters: 1 SNS notification sent, 0 failed. I confirmed the page email arrived and that the latency dashboard showed the spike and the 14.4x crossing (checked by me in Grafana).
- **How I would explain it in an interview:** I moved my SLO alert from a laptop to a real EKS cluster using the Prometheus Operator, injected 600 ms of latency, and measured detection at about two minutes and recovery at about one minute, with a real email through SNS. The lab took shortcuts I can name: node-role permissions instead of IRSA, 1 and 5 minute windows instead of 1 hour and 5 minutes, and no persistent storage.
- **Open questions:** how much of the detection time is the 1 minute rate window versus the 30 s `for`? What would a 1 hour and 5 minute window pair do to detection time for the same drill? Does Pod Identity work for Alertmanager with the same `sigv4` block?

## Phase 4 - Drills
Each drill: time to detect, time to recover, SLO impact, what the alert missed, what the runbook was missing.

### 2026-12-27 - Phase 4 - Drill 1: bad deploy adds latency, alert fires, rollback recovers
- **Goal:** run the first formal drill with a script, measure time to detect and time to recover, and write a post-incident review.
- **What I did:** new session (`make up`, `make images`, `make obs-up`, `make demo-monitored`), in-cluster load generator, 3 minutes of healthy baseline, then `scripts/drill1.sh`: `helm upgrade` with `backend.extraLatencyMs=600`, polled Prometheus every 5 s until the alert fired, held the fault 45 s so the page was sent, `helm rollback demo 1`, polled until the alert cleared. Then `make obs-down` and `terraform destroy`.
- **What I learned:**
  - A scripted drill gives repeatable numbers: the same fault fired in 174 s today against about 125 s timed by hand yesterday. A 50 s spread between two runs means I should quote a range ("2 to 3 minutes"), not one figure.
  - The 5 minute window is the slow part of detection and the fast part of recovery: the alert needs both windows, so it clears as soon as the 1 minute window is clean.
  - With a sequential load generator, request throughput falls when the backend slows (about 4.7 to about 1.2 requests per second), so the load generator understates real impact.
  - `make images` removed the manual build and push steps that cost me time on 2026-12-26.
- **Surprises and mistakes:**
  - The email screenshot showed my account ID and email address in the unsubscribe footer. I cropped it before adding it to the repo. Screenshots need the same secret check as code.
  - The page email carries no runbook link and its "Source" link points to an in-cluster address.
  - I ran `make grafana-password` from the wrong folder again.
  - **The first destroy failed.** After about 9 minutes the node security group and one subnet returned `DependencyViolation`. One network interface named `aws-K8S-...` was left in the VPC with status `available` (detached). The VPC CNI plugin creates these on the nodes, Terraform does not manage them, and it had not been cleaned up when the node terminated. No instances were left, so nothing was billing compute. I deleted the interface in the console (EC2, Network Interfaces) and re-ran `terraform destroy`, which removed the last 3 resources in 10 seconds. Before every teardown, check for stray interfaces in the lab VPC.
- **Decisions and why:** Sloth and OpenTelemetry were left out of this release to keep the published cut small and verified. The README lists them as planned.
- **Evidence (2026-12-27, UTC):** apply 12:17:32 to about 12:30 (about 13 min). Inject 12:36:42, upgrade returned after 12 s, alert pending at +142 s, firing at +174 s, rollback started at +224 s and finished after 9 s, alert cleared and 1 minute bad ratio 0 at +291 s (67 s after the rollback started). Alertmanager SNS counter 1 sent, 0 failed; email received at 7:39 AM EST. Teardown: `make obs-down`, then `terraform destroy` 12:50:08 to 13:21:23 (failed with DependencyViolation, 49 of 52 destroyed, see above), re-run 13:28:16 to 13:28:26 ("Destroy complete! Resources: 3 destroyed"). Afterwards `terraform state list` was empty and AWS queries showed no cluster, instance, tagged VPC, network interface, ECR repository, SNS topic, load balancer, loose volume, NAT gateway or Elastic IP. Full report: `docs/drills/drill-1-bad-deploy-latency.md`.
- **How I would explain it in an interview:** I injected a slow release that Kubernetes could not see, measured that the SLO alert paged me in about three minutes and a one-command rollback restored service in about a minute, and wrote down what the alert and the runbook were missing (no runbook link in the page, no error-rate alert).
- **Open questions:** how much faster does detection get with 1 minute and 5 minute windows tuned differently? What do the production windows (1 hour and 5 minutes) cost in detection time for this fault?

## Phase 5 - Release

### 2026-12-27 - Phase 5 - First public cut
- **Goal:** publish the lab with the work that is real and measured, and say plainly what is not built.
- **What I did:** rewrote the README (architecture diagram, SLO, drill table, shortcuts, what is and is not here), wrote a runbook and the drill 1 report, scanned the full git history and the working tree for account IDs, keys, personal email addresses and employer names, cropped a screenshot that showed my account ID, and moved my private study prompts out of this log.
- **Decisions and why:** Sloth, OpenTelemetry and more drills are listed as planned and not claimed. The first commit carries my real email as author (made on GitHub before I set the no-reply address); I left it, because the address is already public elsewhere and a history rewrite was not worth the risk on release day.

---

## Cost log
Record the real bill after each session. Source: AWS Billing console or Cost Explorer.

| Date | Session | What was running | Hours up | Cost (USD) | Notes |
|---|---|---|---|---|---|
| 2026-12-12 | Phase 1 first apply | EKS 1.35, 2 spot nodes, no NAT | about 0.7 (22:27 to 23:07 UTC, incl. 14 min create, 12 min destroy) | pending Cost Explorer | check tomorrow, tag Project=eks-sre-lab |
| 2026-12-13 | Phase 2 first deploy and drills | EKS 1.35, 2 spot nodes, demo app, no NAT | about 0.75 (16:04 to 16:49 UTC) | pending Cost Explorer | check Dec 14, tag Project=eks-sre-lab |
| 2026-12-26 | Phase 3 Piece 5 Part B | EKS 1.35, 2 spot nodes, demo app, kube-prometheus-stack, SNS, no NAT | about 1.68 (16:11 to 17:52 UTC, incl. 13 min create, 12 min destroy) | pending Cost Explorer | check Dec 28, tag Project=eks-sre-lab |
| 2026-12-27 | Phase 4 drill 1 | EKS 1.35, 2 spot nodes, demo app, kube-prometheus-stack, SNS, no NAT | about 1 (apply 12:17 UTC, cluster destroy started 12:50, cluster gone some minutes later; estimate, the log has no per-resource times) | pending Cost Explorer | check Dec 29, tag Project=eks-sre-lab. Final destroy finished 13:28 after a stray network interface; the leftover VPC pieces are free |

## Things I would do differently
- Put the image build and push in the Makefile from the first session (`make images` came on day four).
- Check `kubectl config current-context` in every command: Docker Desktop's own Kubernetes silently switched my context once.
- Set the Grafana memory limit to 512Mi from the start (256Mi was OOMKilled).
- Add a `runbook_url` annotation to the alert before the first drill, so the page links to the runbook.
- Run the load generator as a fixed-rate client; a sequential one slows down when the service slows down and understates the impact.

## Interview stories (pick the best 3 at release)
1. **Healthy to Kubernetes, broken for users (2026-12-13):** a 30% injected error rate left every pod Ready; only request metrics showed it. Rolled back in 8 s. Led to building the SLO alert.
2. **SLO alert and rollback drill (2026-12-27):** 600 ms of injected latency, alert firing at 174 s, SNS page delivered, one-command rollback, alert cleared 67 s later; found that the page had no runbook link.
3. **Grafana crash loop (2026-12-26):** read the restart reason (`OOMKilled`) from the pod status, raised the limit from 256Mi to 512Mi, re-ran `helm upgrade`, and the new Grafana pod came up healthy. Prometheus was not touched, so its metrics were kept.
