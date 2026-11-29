output "name" {
  description = "Name of the backup vault."
  value       = aws_backup_vault.this.name
}

output "arn" {
  description = "ARN of the backup vault."
  value       = aws_backup_vault.this.arn
}
