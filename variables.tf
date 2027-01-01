variable "region" {
  default     = "us-west-2"
  description = "AWS region"
  type        = string
}

variable "name" {
  description = "the name of your stack, e.g. \"demo\""
  type        = string
}

variable "environment" {
  description = "the name of your environment, e.g. \"prod\""
  type        = string
  default     = "prod"
}

variable "availability_zones" {
  description = "List of availability zones, defaults to us-west-2a, us-west-2b and us-west-2c. If set to something other than the defaults, both private_subnets and public_subnets have to be defined as well"
  type        = list(string)
  default     = ["us-west-2a", "us-west-2b", "us-west-2c"]
}

variable "cidr" {
  description = "The CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "private_subnets" {
  description = "a list of CIDRs for private subnets in your VPC, must be set if the cidr variable is defined, needs to have as many elements as there are availability zones"
  type        = list(string)
  default     = ["10.0.0.0/20", "10.0.32.0/20", "10.0.64.0/20"]
  validation {
    condition     = length(var.private_subnets) == length(var.availability_zones)
    error_message = "private_subnets must contain one subnet per availability zone. Got ${length(var.private_subnets)} subnets and ${length(var.availability_zones)} availability zones."
  }
}

variable "public_subnets" {
  description = "a list of CIDRs for public subnets in your VPC, must be set if the cidr variable is defined, needs to have as many elements as there are availability zones"
  type        = list(string)
  default     = ["10.0.16.0/20", "10.0.48.0/20", "10.0.80.0/20"]
  validation {
    condition     = length(var.public_subnets) == length(var.availability_zones)
    error_message = "public_subnets must contain one subnet per availability zone. Got ${length(var.public_subnets)} subnets and ${length(var.availability_zones)} availability zones."
  }
}

variable "service_desired_count" {
  description = "Number of tasks running in parallel"
  type        = number
  default     = 1
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 8080
}

variable "container_cpu" {
  description = "The number of cpu units used by the task"
  type        = number
  default     = 512
}

variable "container_memory" {
  description = "The amount (in MiB) of memory used by the task"
  type        = number
  default     = 2048
}

variable "health_check_path" {
  description = "Http path for task health check"
  type        = string
  default     = "/"
}

variable "alb_certificate_arn" {
  description = "ARN of the ACM certificate the ALB serves, in the stack's region. It must cover admin_front_domain, because CloudFront forwards the viewer's Host header and validates the origin certificate against it"
  type        = string
  default     = "arn:aws:acm:region:account:certificate/certificate_ID"
}

# CloudFront only reads certificates from us-east-1. If the stack itself runs in
# us-east-1, the same certificate can serve both the ALB and CloudFront.
variable "cloudfront_certificate_arn" {
  description = "ARN of the ACM certificate CloudFront serves. It must live in us-east-1"
  type        = string
  default     = "arn:aws:acm:region:account:certificate/certificate_ID"
}

variable "app_bucket" {
  description = "Bucket used by the application, created outside this stack. Empty grants the task no bucket access"
  type        = string
  default     = ""
}

variable "admin_front_domain" {
  description = "Domain name that serves the admin frontend"
  type        = string
  default     = "bucket-name.com"
}

variable "admin_front_bucket" {
  description = "Bucket name that stores the admin frontend"
  type        = string
  default     = "bucket-name.com"
}

variable "zone_id" {
  description = "ID from hosted zone"
  type        = string
  default     = "Z011112222333D0ZJTJ"
}

variable "secrets_arn" {
  description = "Full ARNs of existing Secrets Manager secrets the task is allowed to read, including the six random characters AWS adds to the end"
  type        = list(string)
  default     = ["arn:aws:secretsmanager:us-east-2:111122223333:secret:SecretName-AbCdEf"]

  # IAM compares the whole ARN, so one without the suffix matches nothing and
  # the task fails to start. IAM wildcards (* and ?) do match, so allow them.
  validation {
    condition     = alltrue([for arn in var.secrets_arn : can(regex(":secret:[^:]*(-[A-Za-z0-9]{6}|[*?])$", arn))])
    error_message = "Each secrets_arn must be a full secret ARN, ending in a hyphen and six random characters, with no JSON key. Get it with: aws secretsmanager describe-secret --secret-id NAME --query ARN --output text"
  }
}

variable "secrets_values" {
  description = "Secrets injected into the container as environment variables, as {name, valueFrom} pairs. valueFrom starts with the full secret ARN, as in secrets_arn"
  type = list(object({
    name      = string
    valueFrom = string
  }))
  default = [
    {
      valueFrom = "arn:aws:secretsmanager:us-east-2:111122223333:secret:SecretName-AbCdEf:VARIABLE_NAME::",
      name      = "VARIABLE_NAME"
    }
  ]
}

variable "single_nat_gateway" {
  description = "Run one shared NAT gateway instead of one per AZ. Cheaper, but private subnets lose egress if that AZ fails"
  type        = bool
  default     = false
}

variable "log_retention_days" {
  description = "Days to keep the ECS task logs in CloudWatch. 0 keeps them forever"
  type        = number
  default     = 90
}

variable "container_insights" {
  description = "Enable ECS Container Insights. Off by default because it adds CloudWatch cost"
  type        = bool
  default     = false
}
