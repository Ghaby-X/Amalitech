locals {
  name = "${var.project}-${var.environment}"
}

data "aws_caller_identity" "current" {}

module "kms" {
  source = "../../modules/security/kms_key"

  alias                            = local.name
  description                      = "${local.name}: logs, budget alert topic, Config snapshots"
  deletion_window_in_days          = 7
  allow_cloudwatch_logs            = true
  sns_publisher_service_principals = ["budgets.amazonaws.com"]
  allow_config_delivery            = true
}

module "vpc" {
  source = "../../modules/networking/vpc"

  name        = local.name
  cidr_block  = "10.140.0.0/16"
  az_count    = 3
  kms_key_arn = module.kms.arn
}

# Part 3: cost-aware stateless tier - On-Demand base, Spot above it.
module "web" {
  source = "../../modules/compute/spot_asg"

  name               = "lab-dom13-cost-web"
  vpc_id             = module.vpc.vpc_id
  public_subnet_ids  = module.vpc.public_subnet_ids
  private_subnet_ids = module.vpc.private_subnet_ids
  cost_center        = var.cost_center
}

# Part 2: governance.
module "budget" {
  source = "../../modules/governance/budget_alerts"

  name              = local.name
  monthly_limit_usd = var.budget_limit_usd
  alert_email       = var.budget_alert_email
  kms_key_arn       = module.kms.arn
}

module "config_rules" {
  source = "../../modules/governance/config_rules"

  name        = local.name
  kms_key_arn = module.kms.arn
}

module "tag_enforcement" {
  source = "../../modules/governance/tag_enforcement"

  name                   = local.name
  trusted_principal_arns = [data.aws_caller_identity.current.arn]
}

# Part 1: automatic clean-up of unattached volumes.
module "ebs_gc" {
  source = "../../modules/automation/ebs_gc_lambda"

  name            = "${local.name}-ebs-gc"
  source_file     = "${path.module}/../../../audit/ebs_gc.py"
  dry_run         = var.ebs_gc_dry_run
  scope_tag_key   = "Project"
  scope_tag_value = var.project
  kms_key_arn     = module.kms.arn
}
