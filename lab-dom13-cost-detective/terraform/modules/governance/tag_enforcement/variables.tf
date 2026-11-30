variable "name" {
  description = "Name prefix for the role and policy."
  type        = string
}

variable "required_tag_key" {
  description = "Tag that must be supplied when launching an instance."
  type        = string
  default     = "CostCenter"
}

variable "allowed_value_pattern" {
  description = "Pattern the tag value must match (IAM StringLike: * and ? wildcards)."
  type        = string
  default     = "CC-*"
}

variable "trusted_principal_arns" {
  description = "IAM principals allowed to assume the developer role."
  type        = list(string)
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
