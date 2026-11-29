variable "identifier" {
  description = "DB instance identifier."
  type        = string
}

variable "engine_version" {
  description = "PostgreSQL version. A major version only (e.g. \"18\") takes the default minor and lets auto minor upgrades apply without drift."
  type        = string
  default     = "18"
}

variable "instance_class" {
  description = "DB instance class."
  type        = string
  default     = "db.t4g.micro"
}

variable "multi_az" {
  description = "Run a synchronous standby in a second AZ (protects against an AZ failure, not a region failure)."
  type        = bool
  default     = false
}

variable "db_name" {
  description = "Name of the database created on the instance."
  type        = string
}

variable "master_username" {
  description = "Master username. The password is generated and managed by RDS in Secrets Manager."
  type        = string
}

variable "allocated_storage" {
  description = "Initial storage in GiB."
  type        = number
  default     = 20
}

variable "max_allocated_storage" {
  description = "Upper limit for storage autoscaling in GiB."
  type        = number
  default     = 50
}

variable "kms_key_arn" {
  description = "Customer-managed KMS key for storage, the master user secret and the exported log groups."
  type        = string
}

variable "db_subnet_group_name" {
  description = "DB subnet group (private subnets)."
  type        = string
}

variable "db_security_group_id" {
  description = "Security group attached to the instance."
  type        = string
}

variable "parameter_group_name" {
  description = "DB parameter group."
  type        = string
}

variable "backup_retention_period" {
  description = "Days RDS keeps its own automated backups (0 disables them)."
  type        = number
  default     = 7
}

variable "cloudwatch_logs_exports" {
  description = "Log types exported to CloudWatch Logs."
  type        = list(string)
  default     = ["postgresql", "upgrade"]
}

variable "log_retention_days" {
  description = "Retention of the exported log groups."
  type        = number
  default     = 14
}

variable "deletion_protection" {
  description = "Block deletion of the instance until this is turned off."
  type        = bool
  default     = true
}

variable "skip_final_snapshot" {
  description = "Delete without taking a final snapshot."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to the instance - include the tag the AWS Backup plan selects on."
  type        = map(string)
  default     = {}
}
