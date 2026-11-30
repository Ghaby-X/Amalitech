variable "name" {
  description = "Name prefix."
  type        = string
}

variable "required_tag_key" {
  description = "Tag every EC2 instance and volume must carry."
  type        = string
  default     = "CostCenter"
}

variable "recorded_resource_types" {
  description = "Resource types AWS Config records. Recording only what the rules need keeps Config's per-item cost low."
  type        = list(string)
  default     = ["AWS::EC2::Instance", "AWS::EC2::Volume", "AWS::EC2::EIP"]
}

variable "kms_key_arn" {
  description = "KMS key for the delivery bucket (its policy must allow config.amazonaws.com)."
  type        = string
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
