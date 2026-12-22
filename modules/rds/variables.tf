variable "name" {
  description = "the name of your stack, e.g. \"demo\""
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.name))
    error_message = "name must start with a lowercase letter and contain only lowercase letters, digits and hyphens: the parameter group name and the database name are built from it."
  }
}

variable "environment" {
  description = "the name of your environment, e.g. \"prod\""
  type        = string
}

variable "subnets" {
  description = "Comma separated list of subnet IDs"
  type        = list(object({ id = string }))
}

variable "rds_security_groups" {
  description = "Comma separated list of security groups"
  type        = list(string)
}

variable "username" {
  description = "Master username. RDS generates and rotates the password itself"
  type        = string
  default     = "admin"
}

variable "instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t4g.micro"
}

variable "engine_version" {
  description = "MySQL major.minor version; RDS owns the patch level. Also picks the parameter group family. 8.0 is billed under RDS Extended Support"
  type        = string
  default     = "8.4"

  validation {
    condition     = contains(["8.0", "8.4"], var.engine_version)
    error_message = "engine_version must be \"8.0\" or \"8.4\": major.minor only, with a matching mysql<version> parameter group family."
  }
}

variable "allocated_storage" {
  description = "Initial storage in GiB. RDS enforces a floor of 20 for SSD-backed MySQL"
  type        = number
  default     = 20
}

variable "max_allocated_storage" {
  description = "Ceiling for storage autoscaling in GiB. 0 disables autoscaling"
  type        = number
  default     = 100
}

variable "backup_retention_period" {
  description = "Days of automated backups to keep. Also the point-in-time recovery window"
  type        = number
  default     = 7
}

variable "backup_window" {
  description = "Daily UTC window for automated backups"
  type        = string
  default     = "03:00-04:00"
}

variable "maintenance_window" {
  description = "Weekly UTC window for RDS-initiated maintenance"
  type        = string
  default     = "Mon:04:30-Mon:05:30"
}

variable "multi_az" {
  description = "Run a synchronous standby in a second availability zone"
  type        = bool
  default     = false
}

variable "monitoring_interval" {
  description = "Enhanced monitoring granularity in seconds. 0 disables it; any other value provisions the monitoring role"
  type        = number
  default     = 0
}

variable "performance_insights_enabled" {
  description = "Collect query-level performance data. Unsupported on micro and small burstable classes, including the default"
  type        = bool
  default     = false
}

variable "auto_minor_version_upgrade" {
  description = "Let RDS apply minor engine upgrades in the maintenance window"
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "Refuse to delete the instance until this is turned off"
  type        = bool
  default     = true
}

variable "skip_final_snapshot" {
  description = "Destroy without a final snapshot. Only for disposable environments"
  type        = bool
  default     = false
}

variable "storage_encrypted" {
  description = "Encrypt storage at rest. Changing it replaces the instance, so an existing unencrypted database sets false until it is migrated"
  type        = bool
  default     = true
}

variable "kms_key_id" {
  description = "Customer-managed KMS key for storage encryption. Empty uses the AWS-managed RDS key"
  type        = string
  default     = ""
}
