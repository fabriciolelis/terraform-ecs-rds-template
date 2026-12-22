output "plan_role_arn" {
  description = "Set as the AWS_PLAN_ROLE_ARN repository variable"
  value       = aws_iam_role.plan.arn
}

output "deploy_role_arn" {
  description = "Set as the AWS_DEPLOY_ROLE_ARN repository variable"
  value       = aws_iam_role.deploy.arn
}
