# Repository variables for the GitHub Actions workflow - set them with
# scripts/sync-github-vars.sh.
output "pipeline_config" {
  description = "Values the CI pipeline needs"
  value = {
    DOM13_AWS_REGION                = var.region
    DOM13_BUILD_ROLE_ARN            = module.github_oidc_roles.build_role_arn
    DOM13_PUBLISH_ROLE_ARN          = module.github_oidc_roles.publish_role_arn
    DOM13_CODEARTIFACT_DOMAIN       = module.codeartifact.domain_name
    DOM13_CODEARTIFACT_DOMAIN_OWNER = module.codeartifact.domain_owner
    DOM13_CODEARTIFACT_REPOSITORY   = module.codeartifact.repository_name
    DOM13_ECR_REPOSITORY_URL        = module.ecr.repository_url
  }
}

# Everything scripts/dr-drill.sh needs from the primary side.
output "drill_config" {
  description = "Primary-side values for the DR drill"
  value = {
    region                 = var.region
    db_instance_identifier = module.rds.identifier
    db_instance_arn        = module.rds.arn
    db_name                = module.rds.db_name
    db_probe_function_name = module.db_probe.function_name
    backup_vault_name      = module.backup_vault.name
    backup_role_arn        = module.backup_role.arn
    backup_retention_days  = var.backup_retention_days
  }
}

output "ecr_repository_url" {
  value = module.ecr.repository_url
}

output "backup_plan_id" {
  value = module.backup_plan.id
}
