variable "name" {
  description = "Name prefix for the VPC and its resources."
  type        = string
}

variable "cidr_block" {
  description = "VPC CIDR block (a /16; each subnet is a /24 carved from it)."
  type        = string
}

variable "az_count" {
  description = "Number of availability zones to spread subnets across. More AZs give Spot more capacity pools."
  type        = number
  default     = 3
}

variable "kms_key_arn" {
  description = "KMS key for the flow log group."
  type        = string
}

variable "flow_logs_retention_days" {
  description = "Retention of the VPC flow log group."
  type        = number
  default     = 7
}

variable "interface_endpoints" {
  description = "AWS services reached privately through interface endpoints (e.g. ssm, logs). Each costs per hour per AZ, so list only what the instances need."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
