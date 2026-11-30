variable "region" {
  description = "Region for the sandbox. eu-north-1 has no other team's AWS Config setup in this shared account."
  type        = string
  default     = "eu-north-1"
}

variable "project" {
  description = "Project tag - also the scope tag for the EBS garbage collector."
  type        = string
  default     = "lab-dom13-cost-detective"
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "sandbox"
}

variable "cost_center" {
  description = "CostCenter tag for the workload."
  type        = string
  default     = "CC-1042"
}

variable "budget_limit_usd" {
  description = "Monthly budget in USD."
  type        = number
  default     = 50
}

variable "budget_alert_email" {
  description = "Email for budget alerts. Pass on the command line (TF_VAR_budget_alert_email), never commit it."
  type        = string
  sensitive   = true
}

variable "ebs_gc_dry_run" {
  description = "Whether the scheduled EBS garbage collector only reports."
  type        = bool
  default     = true
}
