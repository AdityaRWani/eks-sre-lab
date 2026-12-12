terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.81"
    }
  }

  # Bucket is passed at init time (it contains the account ID, so it is not
  # committed): the Makefile runs `terraform init -backend-config=bucket=...`.
  backend "s3" {
    key          = "lab/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project   = "eks-sre-lab"
      ManagedBy = "terraform"
      Stack     = "lab"
    }
  }
}
