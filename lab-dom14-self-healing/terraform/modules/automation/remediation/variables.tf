variable "name" {
  description = "Name of the remediation function and rule."
  type        = string
}

variable "source_file" {
  description = "Path to remediation.py."
  type        = string
}

variable "asg_name" {
  description = "Auto Scaling group to heal."
  type        = string
}

variable "asg_arn" {
  description = "Auto Scaling group ARN (scale-out permission)."
  type        = string
}

variable "service_tag_value" {
  description = "Value of the instances' Service tag: SSM commands are only allowed on instances carrying it."
  type        = string
}

variable "trigger_alarm_arns" {
  description = "Alarms whose transition to ALARM runs the remediation."
  type        = list(string)
}

variable "cpu_alarm_name" {
  description = "The CPU saturation alarm (the remediation also scales out for it)."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key for the log group."
  type        = string
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
