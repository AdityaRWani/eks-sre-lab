variable "region" {
  type    = string
  default = "us-east-1"
}

variable "github_owner" {
  type    = string
  default = "AdityaRWani"
}

variable "github_repo" {
  type    = string
  default = "eks-sre-lab"
}

variable "alert_email" {
  type        = string
  description = "Where budget alerts go. Set in a gitignored terraform.tfvars, never commit it."
}
