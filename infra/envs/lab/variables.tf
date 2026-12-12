variable "region" {
  type    = string
  default = "us-east-1"
}

variable "cluster_name" {
  type    = string
  default = "eks-sre-lab"
}

variable "cluster_version" {
  type        = string
  default     = "1.35"
  description = "Check the EKS supported-versions page before apply; pick a standard-support version."
}

variable "node_instance_types" {
  type        = list(string)
  default     = ["t3.medium", "t3a.medium"]
  description = "Several types widen the spot pool. t3.medium allows 17 pods per node."
}

variable "node_count" {
  type    = number
  default = 2
}

variable "api_allowed_cidrs" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = "Who may reach the public Kubernetes API endpoint. IAM auth still applies. Narrow to your own IP/32 in terraform.tfvars."
}
