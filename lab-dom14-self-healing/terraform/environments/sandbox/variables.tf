variable "region" {
  description = "Region for the sandbox."
  type        = string
  default     = "eu-north-1"
}

variable "project" {
  description = "Project tag."
  type        = string
  default     = "lab-dom14-self-healing"
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "sandbox"
}

variable "alert_email" {
  description = "Engineer paged when self-healing fails. Pass on the command line (TF_VAR_alert_email), never commit it."
  type        = string
  sensitive   = true
}

variable "requests_per_second" {
  description = "Synthetic traffic rate."
  type        = number
  default     = 5
}
