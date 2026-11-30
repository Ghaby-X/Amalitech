variable "name" {
  description = "Function name."
  type        = string
}

variable "source_file" {
  description = "Path to ebs_gc.py."
  type        = string
}

variable "schedule_expression" {
  description = "When the collector runs (EventBridge Scheduler expression, UTC)."
  type        = string
  default     = "cron(0 6 * * ? *)"
}

variable "dry_run" {
  description = "Report only. Set false to delete on the schedule."
  type        = bool
  default     = true
}

variable "min_age_hours" {
  description = "Only volumes unattached-and-older than this are collected."
  type        = number
  default     = 24
}

variable "snapshot_before_delete" {
  description = "Take a final snapshot of each volume before deleting it."
  type        = bool
  default     = true
}

variable "scope_tag_key" {
  description = "Tag key the collector is limited to (enforced in IAM as well as in code)."
  type        = string
}

variable "scope_tag_value" {
  description = "Tag value the collector is limited to."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key for the function's log group."
  type        = string
}

variable "log_retention_days" {
  description = "Log retention."
  type        = number
  default     = 14
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
