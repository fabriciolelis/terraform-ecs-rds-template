provider "aws" {
  region = var.region
}

resource "random_password" "origin_verify" {
  length  = 48
  special = false
}

module "vpc" {
  source             = "./modules/vpc"
  name               = var.name
  cidr               = var.cidr
  private_subnets    = var.private_subnets
  public_subnets     = var.public_subnets
  availability_zones = var.availability_zones
  environment        = var.environment
  single_nat_gateway = var.single_nat_gateway
}

module "security_groups" {
  source         = "./modules/security-groups"
  name           = var.name
  vpc_id         = module.vpc.id
  environment    = var.environment
  container_port = var.container_port
}

module "ecr" {
  source      = "./modules/ecr"
  name        = var.name
  environment = var.environment
}


module "alb" {
  source               = "./modules/alb"
  name                 = var.name
  vpc_id               = module.vpc.id
  subnets              = module.vpc.public_subnets
  environment          = var.environment
  alb_security_groups  = [module.security_groups.alb]
  alb_tls_cert_arn     = var.alb_certificate_arn
  health_check_path    = var.health_check_path
  origin_verify_secret = random_password.origin_verify.result
}


module "frontend" {
  source               = "./modules/s3"
  zone_id              = var.zone_id
  bucket_name          = var.admin_front_bucket
  domain_name          = var.admin_front_domain
  api_endpoint         = module.alb.alb_dns_name
  certificate_arn      = var.cloudfront_certificate_arn
  origin_verify_secret = random_password.origin_verify.result
}

module "rds" {
  source              = "./modules/rds"
  name                = var.name
  environment         = var.environment
  subnets             = module.vpc.private_subnets
  rds_security_groups = [module.security_groups.rds_sg]
}

module "ecs" {
  source                      = "./modules/ecs"
  name                        = var.name
  environment                 = var.environment
  region                      = var.region
  subnets                     = module.vpc.private_subnets
  aws_alb_target_group_arn    = module.alb.aws_alb_target_group_arn
  ecs_service_security_groups = [module.security_groups.ecs_tasks, module.security_groups.db_access_sg]
  container_port              = var.container_port
  container_cpu               = var.container_cpu
  container_memory            = var.container_memory
  service_desired_count       = var.service_desired_count
  container_environment = [
    { name  = "AWS_BUCKET_NAME",
      value = var.app_bucket
    },
    # Deprecated, removed in 3.0.0: it holds the bucket name, not a log stream.
    { name  = "AWS_CLOUD_WATCH_STREAM",
      value = var.app_bucket
    },
    {
      name  = "AWS_REGION",
      value = var.region
    },
    {
      name  = "DATABASE_URL",
      value = module.rds.hostname
    },
    {
      name  = "DATABASE_NAME",
      value = module.rds.database-name
    },
    {
      name  = "DATABASE_SECRET_ARN",
      value = module.rds.master_user_secret_arn
    }
  ]
  container_secrets      = var.secrets_values
  aws_ecr_repository_url = module.ecr.aws_ecr_repository_url
  container_secrets_arns = concat(var.secrets_arn, [module.rds.master_user_secret_arn])
  app_bucket             = var.app_bucket
  log_retention_days     = var.log_retention_days
  container_insights     = var.container_insights
}

