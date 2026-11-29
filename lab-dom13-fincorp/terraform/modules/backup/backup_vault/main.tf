# An AWS Backup vault encrypted with a customer-managed key, optionally with
# Vault Lock so recovery points can't be deleted or shortened before their
# minimum retention - by anyone, including administrators.

resource "aws_backup_vault" "this" {
  name        = var.name
  kms_key_arn = var.kms_key_arn
  # Lets `terraform destroy` delete the vault together with its recovery
  # points (the lock is removed first - it depends on the vault).
  force_destroy = var.force_destroy

  tags = var.tags
}

# Governance mode (no changeable_for_days): enforced for everyone except
# principals explicitly allowed backup:DeleteBackupVaultLockConfiguration,
# so the lab can still be torn down. Compliance mode would become immutable -
# even to AWS - three days after it is set.
resource "aws_backup_vault_lock_configuration" "this" {
  count = var.lock == null ? 0 : 1

  backup_vault_name  = aws_backup_vault.this.name
  min_retention_days = var.lock.min_retention_days
  max_retention_days = var.lock.max_retention_days
}
