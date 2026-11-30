output "id" {
  description = "ID of the backup plan."
  value       = aws_backup_plan.this.id
}

output "arn" {
  description = "ARN of the backup plan."
  value       = aws_backup_plan.this.arn
}
