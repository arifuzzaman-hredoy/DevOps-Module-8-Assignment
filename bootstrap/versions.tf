terraform {
  required_version = "= 1.15.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Bootstrap intentionally uses local state. Its only job is to create the
  # remote state bucket and lock table that every other configuration uses.
  backend "local" {}
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = "shared"
      Owner       = var.owner
      ManagedBy   = "Terraform"
    }
  }
}
