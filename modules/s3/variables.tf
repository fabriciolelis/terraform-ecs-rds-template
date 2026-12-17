variable "domain_name" {
  description = "Domain name"
  type        = string
}

variable "bucket_name" {
  description = "Bucket name"
  type        = string
}

variable "zone_id" {
  description = "Zone ID"
  type        = string
}

variable "certificate_arn" {
  description = "ARN of the ACM certificate CloudFront serves, which must live in us-east-1"
  type        = string
}

variable "api_endpoint" {
  description = "The dns to api endpoint"
  type        = string
}

variable "origin_verify_secret" {
  description = "Shared secret sent to the API origin as X-Origin-Verify"
  type        = string
  sensitive   = true
}
