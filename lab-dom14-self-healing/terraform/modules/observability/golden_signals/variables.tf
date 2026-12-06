variable "name" {
  description = "Name prefix for the dashboard, alarms and topic."
  type        = string
}

variable "alb_arn_suffix" {
  description = "Load balancer ARN suffix (CloudWatch LoadBalancer dimension)."
  type        = string
}

variable "asg_name" {
  description = "Auto Scaling group name."
  type        = string
}

variable "error_rate_threshold_percent" {
  description = "Error rate (5xx / requests) that triggers remediation."
  type        = number
  default     = 5
}

variable "escalation_minutes" {
  description = "Minutes the error rate must stay above the threshold before a human is paged (gives the remediation time to work)."
  type        = number
  default     = 10
}

variable "cpu_threshold_percent" {
  description = "Average ASG CPU that counts as saturated."
  type        = number
  default     = 80
}

variable "investigation_action_arn" {
  description = "CloudWatch investigation group alarm action. Empty to not start investigations."
  type        = string
  default     = ""
}

variable "remediation_log_group" {
  description = "Log group of the remediation Lambda (shown on the dashboard)."
  type        = string
}

variable "access_log_group" {
  description = "Log group with the app's JSON access log (shown on the dashboard)."
  type        = string
}

variable "alert_email" {
  description = "Engineer paged when remediation doesn't fix the problem."
  type        = string
  sensitive   = true
}

variable "kms_key_arn" {
  description = "KMS key for the escalation topic (its policy must let cloudwatch.amazonaws.com use it)."
  type        = string
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
