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

---

## Phase 1 - Network and EKS in Terraform
(no entries yet)

## Phase 2 - App, Helm, ECR, CI pipeline
(no entries yet)

## Phase 3 - Observability and SLOs
(no entries yet)

## Phase 4 - Drills
Each drill: time to detect, time to recover, SLO impact, what the alert missed, what the runbook was missing.
(no entries yet)

## Phase 5 - Release
(no entries yet)

---

## Cost log
Record the real bill after each session. Source: AWS Billing console or Cost Explorer.

| Date | Session | What was running | Hours up | Cost (USD) | Notes |
|---|---|---|---|---|---|

## Things I would do differently
(fill in as they come up)

## Interview stories (pick the best 3 at release)
(fill in as they come up)
