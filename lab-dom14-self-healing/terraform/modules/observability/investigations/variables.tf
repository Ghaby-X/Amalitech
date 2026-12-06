variable "name" {
  description = "Investigation group name."
  type        = string
}

variable "retention_days" {
  description = "Days investigations are kept."
  type        = number
  default     = 7
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
