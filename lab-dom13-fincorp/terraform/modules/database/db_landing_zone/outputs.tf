output "db_subnet_group_name" {
  description = "Name of the DB subnet group."
  value       = aws_db_subnet_group.this.name
}

output "db_security_group_id" {
  description = "Security group to attach to the DB instance."
  value       = aws_security_group.db.id
}

output "clients_security_group_id" {
  description = "Security group to attach to DB clients."
  value       = aws_security_group.clients.id
}

output "parameter_group_name" {
  description = "Name of the DB parameter group."
  value       = aws_db_parameter_group.this.name
}
