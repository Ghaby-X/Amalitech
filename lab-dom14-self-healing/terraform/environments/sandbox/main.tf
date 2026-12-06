locals {
  name = "techstream"
  tags = { Project = var.project, Environment = var.environment }
}

module "kms" {
  source = "../../modules/security/kms_key"

  alias                            = "${var.project}-${var.environment}"
  description                      = "${var.project}: logs and the escalation topic"
  deletion_window_in_days          = 7
  allow_cloudwatch_logs            = true
  sns_publisher_service_principals = ["cloudwatch.amazonaws.com"]
}

module "vpc" {
  source = "../../modules/networking/vpc"

  name                = local.name
  cidr_block          = "10.150.0.0/16"
  az_count            = 2
  kms_key_arn         = module.kms.arn
  interface_endpoints = ["ssm", "ssmmessages", "ec2messages", "logs", "monitoring"]
}

# 1. The (buggy) application.
module "web" {
  source = "../../modules/compute/web_asg"

  name               = local.name
  vpc_id             = module.vpc.vpc_id
  public_subnet_ids  = module.vpc.public_subnet_ids
  private_subnet_ids = module.vpc.private_subnet_ids
  app_source         = "${path.module}/../../../app/techstream_web.py"
  kms_key_arn        = module.kms.arn
  tags               = local.tags
}

module "traffic" {
  source = "../../modules/automation/load_generator"

  name                = "${local.name}-traffic"
  source_file         = "${path.module}/../../../lambdas/load_generator.py"
  target_url          = "http://${module.web.alb_dns_name}/api/orders"
  requests_per_second = var.requests_per_second
  kms_key_arn         = module.kms.arn
}

# 4. AI root cause analysis.
module "investigations" {
  source = "../../modules/observability/investigations"

  name = local.name
}

# 1 + 3. Golden Signals, alarms and escalation.
module "signals" {
  source = "../../modules/observability/golden_signals"

  name                     = local.name
  alb_arn_suffix           = module.web.alb_arn_suffix
  asg_name                 = module.web.asg_name
  investigation_action_arn = module.investigations.alarm_action_arn
  remediation_log_group    = "/aws/lambda/${local.name}-remediation"
  access_log_group         = module.web.access_log_group
  alert_email              = var.alert_email
  kms_key_arn              = module.kms.arn
}

# 3. Alarm -> EventBridge -> remediation.
module "remediation" {
  source = "../../modules/automation/remediation"

  name               = "${local.name}-remediation"
  source_file        = "${path.module}/../../../lambdas/remediation.py"
  asg_name           = module.web.asg_name
  asg_arn            = module.web.asg_arn
  service_tag_value  = "techstream-web"
  trigger_alarm_arns = [module.signals.error_rate_alarm_arn, module.signals.cpu_alarm_arn]
  cpu_alarm_name     = module.signals.cpu_alarm_name
  kms_key_arn        = module.kms.arn
}
