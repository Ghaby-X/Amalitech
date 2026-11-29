variable "name" {
  description = "Name of the backup plan."
  type        = string
}

variable "vault_name" {
  description = "Vault (in this region) the backups are written to."
  type        = string
}

variable "schedule" {
  description = "When the daily backup runs (AWS Backup cron, UTC)."
  type        = string
  default     = "cron(0 5 * * ? *)"
}

variable "retention_days" {
  description = "Days recovery points are kept in the source vault."
  type        = number
  default     = 7
}

variable "copy_destination_vault_arn" {
  description = "Vault in the DR region every recovery point is copied to."
  type        = string
}

variable "copy_retention_days" {
  description = "Days copies are kept in the destination vault. Must sit inside that vault's lock bounds, if it has one."
  type        = number
  default     = 7
}

variable "iam_role_arn" {
  description = "Role AWS Backup uses to create and copy the backups."
  type        = string
}

variable "selection_tag" {
  description = "Resources with this tag are backed up by the plan."
  type = object({
    key   = string
    value = string
  })
}

variable "tags" {
  description = "Tags for the plan, also applied to every recovery point it creates."
  type        = map(string)
  default     = {}
}
