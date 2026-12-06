variable "name" {
  description = "Function name."
  type        = string
}

variable "description" {
  description = "Function description."
  type        = string
}

variable "source_file" {
  description = "Path to the single-file Python handler."
  type        = string
}

variable "handler" {
  description = "Handler (module.function)."
  type        = string
}

variable "policy_json" {
  description = "Extra IAM policy for the function (used when attach_policy is true); log permissions are always added."
  type        = string
  default     = ""
}

variable "attach_policy" {
  description = "Attach policy_json. A plain bool, so the count is known at plan time."
  type        = bool
  default     = false
}

variable "environment" {
  description = "Environment variables."
  type        = map(string)
  default     = {}
}

variable "timeout" {
  description = "Timeout in seconds."
  type        = number
  default     = 60
}

variable "kms_key_arn" {
  description = "KMS key for the log group."
  type        = string
}

variable "log_retention_days" {
  description = "Log retention."
  type        = number
  default     = 7
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
