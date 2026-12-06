variable "name" {
  description = "Name prefix."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID."
  type        = string
}

variable "public_subnet_ids" {
  description = "Subnets for the load balancer."
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Subnets for the instances."
  type        = list(string)
}

variable "app_source" {
  description = "Path to techstream_web.py."
  type        = string
}

variable "instance_type" {
  description = "Instance type (Graviton)."
  type        = string
  default     = "t4g.small"
}

variable "desired_capacity" {
  description = "Instances normally running."
  type        = number
  default     = 2
}

variable "max_size" {
  description = "Upper bound for scale-out by the remediation."
  type        = number
  default     = 4
}

variable "kms_key_arn" {
  description = "KMS key for the application log group."
  type        = string
}

variable "log_retention_days" {
  description = "Application log retention."
  type        = number
  default     = 7
}

variable "allowed_ingress_cidrs" {
  description = "CIDRs allowed to reach the load balancer on port 80."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
