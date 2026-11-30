variable "name" {
  description = "Name of the backup vault."
  type        = string
}

variable "kms_key_arn" {
  description = "Customer-managed KMS key encrypting recovery points in the vault. Copies into this vault are re-encrypted with it."
  type        = string
}

variable "lock" {
  description = "Vault Lock (governance mode) retention bounds in days. Every recovery point's retention must fall inside them. Null for no lock."
  type = object({
    min_retention_days = number
    max_retention_days = number
  })
  default = null

  validation {
    condition     = var.lock == null || try(var.lock.min_retention_days >= 1 && var.lock.max_retention_days >= var.lock.min_retention_days, false)
    error_message = "min_retention_days must be at least 1 and no greater than max_retention_days."
  }
}

variable "force_destroy" {
  description = "Delete the vault's recovery points when the vault is destroyed."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}
