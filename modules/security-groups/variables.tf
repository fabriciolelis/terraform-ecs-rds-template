variable "name" {
  description = "the name of your stack, e.g. \"demo\""
  type        = string
}

variable "environment" {
  description = "the name of your environment, e.g. \"prod\""
  type        = string
}

variable "vpc_id" {
  description = "The VPC ID"
  type        = string
}

variable "container_port" {
  description = "Ingres and egress port of the container"
  type        = number
}