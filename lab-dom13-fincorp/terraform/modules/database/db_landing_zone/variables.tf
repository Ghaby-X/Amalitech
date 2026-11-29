variable "name" {
  description = "Name for the subnet group, parameter group and security groups."
  type        = string
}

variable "vpc_id" {
  description = "VPC the security groups belong to."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets for the DB subnet group (at least two AZs)."
  type        = list(string)
}

variable "endpoints_security_group_id" {
  description = "Security group of the VPC interface endpoints DB clients reach (Secrets Manager)."
  type        = string
}

variable "parameter_group_family" {
  description = "DB parameter group family, matching the engine major version."
  type        = string
  default     = "postgres18"
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}
