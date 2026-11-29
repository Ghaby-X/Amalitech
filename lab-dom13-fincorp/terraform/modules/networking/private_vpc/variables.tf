variable "name" {
  description = "Name prefix for the VPC and its resources."
  type        = string
}

variable "cidr_block" {
  description = "CIDR block of the VPC."
  type        = string
}

variable "azs" {
  description = "Availability zones, one private subnet each. RDS subnet groups need at least two."
  type        = list(string)

  validation {
    condition     = length(var.azs) >= 2
    error_message = "At least two availability zones are required."
  }
}

variable "private_subnet_cidr_blocks" {
  description = "One CIDR block per availability zone, in the same order as azs."
  type        = list(string)
}

variable "interface_endpoint_services" {
  description = "AWS services reachable from the VPC through interface endpoints, e.g. secretsmanager."
  type        = list(string)
  default     = []
}

variable "kms_key_arn" {
  description = "KMS key encrypting the flow logs log group. Its key policy must allow the CloudWatch Logs service principal."
  type        = string
}

variable "flow_logs_retention_days" {
  description = "Retention of the flow logs log group."
  type        = number
  default     = 14
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}
