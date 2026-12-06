variable "name" {
  description = "Function and schedule name."
  type        = string
}

variable "source_file" {
  description = "Path to load_generator.py."
  type        = string
}

variable "target_url" {
  description = "URL to send traffic to."
  type        = string
}

variable "requests_per_second" {
  description = "Request rate."
  type        = number
  default     = 5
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
