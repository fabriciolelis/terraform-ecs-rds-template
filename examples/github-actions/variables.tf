variable "region" {
  description = "AWS region the stack runs in"
  type        = string
}

variable "github_repository" {
  description = "Repository allowed to assume the roles, as owner/name"
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "github_repository must be owner/name, e.g. octo-org/my-app."
  }
}

variable "deploy_environment" {
  description = "GitHub environment the deploy role is bound to. Jobs outside it cannot assume the role"
  type        = string
  default     = "production"
}

variable "create_oidc_provider" {
  description = "Create the GitHub OIDC provider. Set to false when the account already has one: an account holds one provider per URL"
  type        = bool
  default     = true
}

variable "tf_state_bucket" {
  description = "Bucket holding the stack's Terraform state"
  type        = string
}

variable "tf_state_key" {
  description = "Key of the stack's state object, as passed to -backend-config=key"
  type        = string
}

variable "infra_policy_arns" {
  description = "Managed policies the deploy role uses to apply the stack. The stack creates VPCs, IAM roles, RDS and CloudFront, so the default is broad; replace it with a scoped policy once you know what your stack touches"
  type        = list(string)
  default     = ["arn:aws:iam::aws:policy/AdministratorAccess"]
}

variable "name" {
  description = "The stack's name variable. Scopes the app deploy permissions to the stack's own ECR repository, task family and roles"
  type        = string
}

variable "environment" {
  description = "The stack's environment variable, e.g. prod"
  type        = string
}

variable "frontend_bucket" {
  description = "The stack's frontend_bucket_name output"
  type        = string
}

variable "cloudfront_distribution_id" {
  description = "The stack's cloudfront_distribution_id output"
  type        = string
}
