terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Keep this state apart from the stack's, so the roles outlive any destroy
  # of the stack. With the default AdministratorAccess the deploy role can
  # still change its own trust; narrow infra_policy_arns to prevent that.
  # Supply bucket, key and region at init.
  backend "s3" {
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region
}
