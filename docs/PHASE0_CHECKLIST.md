# Phase 0 checklist (about 3 hours)

Things only you can do are marked **YOU**. Tick as you go.

## A. Install tools (YOU, PowerShell)
Already present: aws cli, docker, git, make, gh, kubectl.
Missing: terraform, helm, tflint.
- [✓] `winget install Hashicorp.Terraform`
- [✓] `winget install Helm.Helm`
- [✓] `winget install TerraformLinters.tflint`
- [✓] Open a new terminal, then `terraform version` (must be 1.10 or newer), `helm version`, `tflint --version`

## B. AWS account hygiene (YOU, AWS console)
- [✓] Use a dedicated AWS account for this lab if you can (a fresh one keeps cost and blast radius clear)
- [✓] Root user: turn on MFA, no access keys
- [✓] Billing: allow IAM access to billing data; turn on "Receive billing alerts"
- [✓] Create an admin identity for daily use (IAM Identity Center user, or an IAM user with MFA) and run `aws configure` or `aws configure sso`
- [✓] `aws sts get-caller-identity` shows that identity, not root
- [✓] Set the default region to us-east-1

## C. GitHub repo (YOU)
- [✓] Create a PRIVATE repo `AdityaRWani/eks-sre-lab` (empty, no README)
- [✓] Settings, Environments: create `lab-apply` (restricted to `main`; required reviewers are not available for private repos on this plan, so apply is manual-dispatch only)
- [✓] Local repo pushed to GitHub

## D. Bootstrap (YOU run, I review the plan output)
In PowerShell, from the repo folder:
```
cd bootstrap
copy terraform.tfvars.example terraform.tfvars
notepad terraform.tfvars        # put your real alert email, file is gitignored
terraform init
terraform plan -out tfplan
```
- [✓] Paste the plan summary to me. I check it creates only: S3 state bucket (+versioning, encryption, public block), OIDC provider, 2 IAM roles, 2 budgets
- [✓] `terraform apply tfplan`
- [✓] Confirm the budget email subscription arrived and click confirm if asked
- [✓] Note the three outputs (state bucket, plan role ARN, apply role ARN). They contain your account ID: keep them out of the public repo

## E. Done when
- [✓] `terraform output` shows the bucket and both role ARNs
- [✓] A budget exists at USD 10 and USD 25 (console, Billing, Budgets)
- [✓] Nothing billable is running (`aws ec2 describe-instances` is empty; the bootstrap creates only free or near-free resources)

## Known lab trade-off
The apply role uses AdministratorAccess, protected by an environment-only trust. Documented in `bootstrap/main.tf`; tighten before calling it anything but a lab.
