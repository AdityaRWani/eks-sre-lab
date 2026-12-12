# The CI apply role (created in bootstrap) must be able to run kubectl/helm against the cluster.
data "aws_iam_role" "ci_apply" {
  name = "eks-sre-lab-gha-apply"
}

module "network" {
  source       = "../../modules/network"
  name         = var.cluster_name
  cluster_name = var.cluster_name
}

# Community module for the control plane and node group: the plan chose
# "start from well-known modules" for EKS/IAM complexity. The network is
# hand-written so the VPC pieces are understood end to end.
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version

  vpc_id     = module.network.vpc_id
  subnet_ids = module.network.public_subnet_ids

  cluster_endpoint_public_access       = true
  cluster_endpoint_public_access_cidrs = var.api_allowed_cidrs

  # Grants the identity running terraform cluster-admin through an EKS access entry
  # (no aws-auth ConfigMap).
  enable_cluster_creator_admin_permissions = true

  access_entries = {
    ci_apply = {
      principal_arn = data.aws_iam_role.ci_apply.arn
      policy_associations = {
        admin = {
          policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = { type = "cluster" }
        }
      }
    }
  }

  cluster_enabled_log_types = ["api", "audit", "authenticator"]

  eks_managed_node_groups = {
    spot = {
      capacity_type  = "SPOT"
      instance_types = var.node_instance_types
      min_size       = 1
      max_size       = var.node_count + 1
      desired_size   = var.node_count
      disk_size      = 20
    }
  }
}

module "ecr" {
  source       = "../../modules/ecr"
  repositories = ["eks-sre-lab/frontend", "eks-sre-lab/backend"]
}
