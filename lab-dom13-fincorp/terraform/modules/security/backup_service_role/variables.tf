variable "name" {
  description = "Name of the IAM role."
  type        = string
}

variable "description" {
  description = "Description of the IAM role."
  type        = string
}

variable "allow_backup" {
  description = "Attach AWSBackupServiceRolePolicyForBackup (create and copy recovery points)."
  type        = bool
  default     = false
}

variable "allow_restore" {
  description = "Attach AWSBackupServiceRolePolicyForRestores (restore from recovery points)."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}
