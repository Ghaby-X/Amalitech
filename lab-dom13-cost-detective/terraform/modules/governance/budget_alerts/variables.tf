variable "name" {
  description = "Name for the budget and its SNS topic."
  type        = string
}

variable "monthly_limit_usd" {
  description = "Monthly cost budget in USD."
  type        = number
  default     = 50
}

variable "forecast_threshold_percent" {
  description = "Alert when forecasted month-end spend exceeds this % of the limit."
  type        = number
  default     = 100
}

variable "actual_threshold_percent" {
  description = "Alert when actual month-to-date spend exceeds this % of the limit."
  type        = number
  default     = 80
}

variable "alert_email" {
  description = "Email subscribed to the alert topic. AWS sends a confirmation link that must be clicked."
  type        = string
  sensitive   = true
}

variable "kms_key_arn" {
  description = "KMS key encrypting the SNS topic (its policy must let budgets.amazonaws.com use it)."
  type        = string
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
