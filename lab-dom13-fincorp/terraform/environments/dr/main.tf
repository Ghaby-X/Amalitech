# DR region: everything a restore needs, standing by before any failure -
# a locked vault receiving copies of the primary's backups, and a landing
# zone (private network, DB subnet group, security groups, parameter group,
# db-probe) for the restored database. No database runs here until a restore.

# --- Security ---

# Its own key: cross-region copies are re-encrypted with the destination
# vault's key, so the DR copies don't depend on the primary region's KMS.
module "kms_key" {
  source = "../../modules/security/kms_key"

  alias                   = local.name
  description             = "${local.name} - backup vault, restored DB, its secret and logs"
  deletion_window_in_days = 7
  allow_cloudwatch_logs   = true
}

# --- Backup ---

module "backup_vault" {
  source = "../../modules/backup/backup_vault"

  name          = local.name
  kms_key_arn   = module.kms_key.arn
  lock          = var.vault_lock
  force_destroy = true
}

module "restore_role" {
  source = "../../modules/security/backup_service_role"

  name          = "${local.name}-restore"
  description   = "AWS Backup restores into the DR region"
  allow_restore = true
}

# --- Landing zone ---

module "vpc" {
  source = "../../modules/networking/private_vpc"

  name                        = local.name
  cidr_block                  = var.vpc_cidr_block
  azs                         = local.azs
  private_subnet_cidr_blocks  = var.private_subnet_cidr_blocks
  interface_endpoint_services = ["secretsmanager"]
  kms_key_arn                 = module.kms_key.arn
}

module "db_landing_zone" {
  source = "../../modules/database/db_landing_zone"

  name                        = local.name
  vpc_id                      = module.vpc.vpc_id
  subnet_ids                  = module.vpc.private_subnet_ids
  endpoints_security_group_id = module.vpc.endpoints_security_group_id
}

# No default connection settings: the restored DB and its secret only exist
# after a restore, so the drill passes them in each invocation.
module "db_probe" {
  source = "../../modules/database/db_probe"

  name              = "${local.name}-db-probe"
  source_dir        = "${path.module}/../../../db-probe/dist"
  subnet_ids        = module.vpc.private_subnet_ids
  security_group_id = module.db_landing_zone.clients_security_group_id
  kms_key_arn       = module.kms_key.arn
}
