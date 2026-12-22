terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Keep this state apart from the stack's: the roles must outlive any
  # destroy of the stack, and the stack's pipeline must not be able to
  # rewrite its own trust. Supply bucket, key and region at init.
  backend "s3" {
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region
}
