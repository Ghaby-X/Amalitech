# A private, encrypted RDS for PostgreSQL instance whose master password is
# generated and rotated by RDS in Secrets Manager - nobody ever sees or types it.

# RDS creates these log groups on first export if they don't exist - without
# encryption and with no expiry. Creating them first sets both.
resource "aws_cloudwatch_log_group" "exports" {
  for_each = toset(var.cloudwatch_logs_exports)

  name              = "/aws/rds/instance/${var.identifier}/${each.key}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn

  tags = var.tags
}

resource "aws_db_instance" "this" {
  identifier = var.identifier

  engine         = "postgres"
  engine_version = var.engine_version
  # Major version pinned, minor versions patched in the maintenance window.
  auto_minor_version_upgrade = true
  instance_class             = var.instance_class
  multi_az                   = var.multi_az

  db_name  = var.db_name
  username = var.master_username
  # RDS generates the password and keeps it in Secrets Manager, encrypted
  # with our key; it is never in Terraform state.
  manage_master_user_password   = true
  master_user_secret_kms_key_id = var.kms_key_arn
  # Lets applications authenticate with short-lived IAM tokens instead of
  # database passwords.
  iam_database_authentication_enabled = true

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true
  kms_key_id            = var.kms_key_arn

  db_subnet_group_name   = var.db_subnet_group_name
  vpc_security_group_ids = [var.db_security_group_id]
  parameter_group_name   = var.parameter_group_name
  publicly_accessible    = false
  port                   = 5432

  # RDS's own automated backups (point-in-time restore inside this region).
  # Cross-region DR comes from AWS Backup, selected by tag.
  backup_retention_period = var.backup_retention_period
  copy_tags_to_snapshot   = true

  enabled_cloudwatch_logs_exports = var.cloudwatch_logs_exports

  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.identifier}-final"
  delete_automated_backups  = true

  tags = var.tags

  depends_on = [aws_cloudwatch_log_group.exports]
}
