# --- Security ---

# One customer-managed key for this region's data at rest: packages, images,
# the DB, its secret, backups and logs.
module "kms_key" {
  source = "../../modules/security/kms_key"

  alias                   = local.name
  description             = "${local.name} - CodeArtifact, ECR, RDS, Secrets Manager, AWS Backup and CloudWatch Logs"
  deletion_window_in_days = 7
  allow_cloudwatch_logs   = true
}

# --- Part 1: artifact pipeline ---

module "codeartifact" {
  source = "../../modules/artifacts/codeartifact"

  domain_name              = "fincorp"
  repository_name          = "fincorp-npm"
  upstream_repository_name = "npm-public-proxy"
  external_connection      = "public:npmjs"
  kms_key_arn              = module.kms_key.arn
}

module "ecr" {
  source = "../../modules/containers/ecr"

  name             = "fincorp/ledger"
  keep_image_count = var.ecr_keep_image_count
  kms_key_arn      = module.kms_key.arn
  # Sandbox: let `terraform destroy` remove the repo along with its images.
  force_delete = true
}

module "github_oidc_roles" {
  source = "../../modules/security/github_oidc_roles"

  name_prefix          = local.name
  github_repository    = var.github_repository
  publish_environments = [var.github_publish_environment]

  codeartifact_domain_arn     = module.codeartifact.domain_arn
  codeartifact_repository_arn = module.codeartifact.repository_arn
  ecr_repository_arn          = module.ecr.repository_arn
}

# --- Part 2: primary database and its backups ---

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

module "rds" {
  source = "../../modules/database/rds_postgres"

  identifier      = "${local.name}-ledger"
  instance_class  = var.db_instance_class
  db_name         = "ledger"
  master_username = "fincorp_admin"
  kms_key_arn     = module.kms_key.arn

  db_subnet_group_name = module.db_landing_zone.db_subnet_group_name
  db_security_group_id = module.db_landing_zone.db_security_group_id
  parameter_group_name = module.db_landing_zone.parameter_group_name

  deletion_protection = var.db_deletion_protection
  # The drill deletes the DB to simulate losing the region; recovery comes
  # from the cross-region backup copy, not a final snapshot.
  skip_final_snapshot = true

  tags = { (local.backup_selection_tag.key) = local.backup_selection_tag.value }
}

module "db_probe" {
  source = "../../modules/database/db_probe"

  name              = "${local.name}-db-probe"
  source_dir        = "${path.module}/../../../db-probe/dist"
  subnet_ids        = module.vpc.private_subnet_ids
  security_group_id = module.db_landing_zone.clients_security_group_id
  kms_key_arn       = module.kms_key.arn

  environment = {
    DB_HOST       = module.rds.address
    DB_PORT       = tostring(module.rds.port)
    DB_NAME       = module.rds.db_name
    DB_SECRET_ARN = module.rds.master_user_secret_arn
  }
}

module "backup_vault" {
  source = "../../modules/backup/backup_vault"

  name          = local.name
  kms_key_arn   = module.kms_key.arn
  force_destroy = true
}

module "backup_role" {
  source = "../../modules/security/backup_service_role"

  name         = "${local.name}-backup"
  description  = "AWS Backup: daily backups in ${var.region} and copies to the DR region"
  allow_backup = true
}

module "backup_plan" {
  source = "../../modules/backup/backup_plan"

  name                       = "${local.name}-daily"
  vault_name                 = module.backup_vault.name
  retention_days             = var.backup_retention_days
  copy_destination_vault_arn = data.terraform_remote_state.dr.outputs.backup_vault_arn
  copy_retention_days        = var.backup_retention_days
  iam_role_arn               = module.backup_role.arn
  selection_tag              = local.backup_selection_tag
}
