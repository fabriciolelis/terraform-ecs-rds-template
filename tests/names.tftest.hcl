mock_provider "aws" {
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
  mock_resource "aws_iam_role" { defaults = { arn = "arn:aws:iam::111122223333:role/demo" } }
  mock_resource "aws_iam_policy" { defaults = { arn = "arn:aws:iam::111122223333:policy/demo" } }
}

variables {
  name        = "demo"
  environment = "prod"
  subnets     = [{ id = "subnet-1" }, { id = "subnet-2" }]

  rds_security_groups = []

  region                      = "us-west-2"
  ecs_service_security_groups = []
  container_port              = 80
  container_cpu               = 256
  container_memory            = 512
  service_desired_count       = 1
  container_environment       = []
  container_secrets           = []
  container_secrets_arns      = ["arn:aws:secretsmanager:us-west-2:111122223333:secret:demo-app-AbCdEf"]
  aws_ecr_repository_url      = "111122223333.dkr.ecr.us-west-2.amazonaws.com/demo-prod"
  aws_alb_target_group_arn    = "arn:aws:elasticloadbalancing:us-west-2:111122223333:targetgroup/demo-tg-prod/0123456789abcdef"
}

# IAM names are global to an account, and subnet group names to a region.
run "iam_names_include_name_and_environment" {
  command = apply
  module { source = "./modules/ecs" }
  plan_options {
    target = [aws_iam_role.ecs_task_execution_role, aws_iam_role.ecs_task_role, aws_iam_policy.secrets]
  }
  assert {
    condition     = aws_iam_role.ecs_task_execution_role.name == "demo-ecsTaskExecutionRole-prod"
    error_message = "The execution role must have a name of its own in each environment."
  }
  assert {
    condition     = aws_iam_role.ecs_task_role.name == "demo-ecsTaskRole-prod"
    error_message = "The task role must have a name of its own in each environment."
  }
  assert {
    condition     = aws_iam_policy.secrets.name == "demo-task-policy-secrets-prod"
    error_message = "The secrets policy must have a name of its own in each environment."
  }
}

# The run above is the existing stack here. The other environment stands for
# any change of the configured names, such as an upgrade of this template.
run "iam_names_of_an_existing_stack_stay" {
  command = plan
  module { source = "./modules/ecs" }
  variables {
    environment = "dev"
  }
  assert {
    condition     = aws_iam_role.ecs_task_execution_role.name == "demo-ecsTaskExecutionRole-prod"
    error_message = "A new name would replace the execution role of a running stack."
  }
  assert {
    condition     = aws_iam_role.ecs_task_role.name == "demo-ecsTaskRole-prod"
    error_message = "A new name would replace the task role of a running stack."
  }
  assert {
    condition     = aws_iam_policy.secrets.name == "demo-task-policy-secrets-prod"
    error_message = "A new name would replace the secrets policy of a running stack."
  }
}

run "subnet_group_name_includes_name_and_environment" {
  command = apply
  module { source = "./modules/rds" }
  plan_options {
    target = [aws_db_subnet_group.rds_subnet_group]
  }
  assert {
    condition     = aws_db_subnet_group.rds_subnet_group.name == "demo-prod-rds-subnet-group"
    error_message = "The subnet group must have a name of its own in each stack."
  }
}

run "subnet_group_name_of_an_existing_stack_stays" {
  command = plan
  module { source = "./modules/rds" }
  variables {
    name = "shop"
  }
  assert {
    condition     = aws_db_subnet_group.rds_subnet_group.name == "demo-prod-rds-subnet-group"
    error_message = "RDS cannot move an instance to a new subnet group in the same VPC."
  }
}
