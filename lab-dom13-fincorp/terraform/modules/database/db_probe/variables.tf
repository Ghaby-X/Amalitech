variable "name" {
  description = "Name of the Lambda function, its role and log group."
  type        = string
}

variable "source_dir" {
  description = "Built bundle to deploy (db-probe/dist - run scripts/build-db-probe.sh first)."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets the function runs in."
  type        = list(string)
}

variable "security_group_id" {
  description = "DB clients security group (PostgreSQL to the DB, HTTPS to the endpoints)."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key encrypting the log group and the DB secrets the function reads."
  type        = string
}

variable "environment" {
  description = "Default connection settings (DB_HOST, DB_PORT, DB_NAME, DB_SECRET_ARN). Empty where the DB doesn't exist yet, e.g. the DR region."
  type        = map(string)
  default     = {}
}

variable "log_retention_days" {
  description = "Retention of the function's log group."
  type        = number
  default     = 14
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}
