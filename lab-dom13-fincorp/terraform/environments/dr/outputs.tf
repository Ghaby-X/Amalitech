output "region" {
  value = var.region
}

output "kms_key_arn" {
  description = "Key for the restored DB's managed secret"
  value       = module.kms_key.arn
}

output "backup_vault_name" {
  value = module.backup_vault.name
}

output "backup_vault_arn" {
  description = "Copy destination for the primary's backup plan"
  value       = module.backup_vault.arn
}

output "restore_role_arn" {
  value = module.restore_role.arn
}

output "db_subnet_group_name" {
  value = module.db_landing_zone.db_subnet_group_name
}

output "db_security_group_id" {
  value = module.db_landing_zone.db_security_group_id
}

output "db_parameter_group_name" {
  value = module.db_landing_zone.parameter_group_name
}

output "db_probe_function_name" {
  value = module.db_probe.function_name
}
