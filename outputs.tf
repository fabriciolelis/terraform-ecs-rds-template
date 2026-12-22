output "aws_alb_target_group_arn" {
  description = "Target group the service registers into"
  value       = module.alb.aws_alb_target_group_arn
}

output "aws_ecr_repository_url" {
  description = "Repository to push images to"
  value       = module.ecr.aws_ecr_repository_url
}

output "ecs_cluster_name" {
  description = "Cluster name, for deploy tooling"
  value       = module.ecs.cluster_name
}

output "execution_role_arn" {
  description = "Role ECS uses to pull images and inject secrets"
  value       = module.ecs.executionRoleArn
}

output "task_role_arn" {
  description = "Role the application itself runs as"
  value       = module.ecs.taskRoleArn
}

output "cloudfront_domain_name" {
  description = "Distribution domain name"
  value       = module.frontend.cloudfront_domain
}

output "database_secret_arn" {
  description = "Secret holding the RDS master credentials, created and rotated by RDS"
  value       = module.rds.master_user_secret_arn
}

output "ecs_service_name" {
  description = "Service the app deploy updates"
  value       = module.ecs.service_name
}

output "task_definition_family" {
  description = "Task definition family the app deploy registers new revisions into"
  value       = module.ecs.task_definition_family
}

output "container_name" {
  description = "Container whose image the app deploy replaces"
  value       = module.ecs.container_name
}

output "frontend_bucket_name" {
  description = "Bucket the frontend deploy syncs the built site into"
  value       = module.frontend.bucket_name
}

output "cloudfront_distribution_id" {
  description = "Distribution the frontend deploy invalidates"
  value       = module.frontend.distribution_id
}

# Deprecated names, kept so existing pipelines keep working. They will be
# removed in the next major release.

output "executionRoleArn" {
  description = "Deprecated: use execution_role_arn"
  value       = module.ecs.executionRoleArn
}

output "taskRoleArn" {
  description = "Deprecated: use task_role_arn"
  value       = module.ecs.taskRoleArn
}

output "cloudfront_s3-admin-front_domain" {
  description = "Deprecated: use cloudfront_domain_name"
  value       = module.frontend.cloudfront_domain
}
