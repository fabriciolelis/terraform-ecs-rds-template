variable "name" {
  description = "the name of your stack, e.g. \"demo\""
  type        = string
}

variable "environment" {
  description = "the name of your environment, e.g. \"prod\""
  type        = string
}

variable "subnets" {
  description = "Comma separated list of subnet IDs"
  type        = list(object({ id = string }))
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "alb_security_groups" {
  description = "Comma separated list of security groups"
  type        = list(string)
}

variable "alb_tls_cert_arn" {
  description = "The ARN of the certificate that the ALB uses for https"
  type        = string
}

variable "health_check_path" {
  description = "Path to check if the service is healthy, e.g. \"/status\""
  type        = string
}

variable "origin_verify_secret" {
  description = "Shared secret CloudFront sends as X-Origin-Verify, proving the request came through the distribution"
  type        = string
  sensitive   = true
}
