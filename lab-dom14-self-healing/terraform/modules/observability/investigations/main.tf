# CloudWatch investigations: AI-assisted root cause analysis, started
# automatically when a CloudWatch alarm with the investigation group as its
# action fires. It correlates metrics, logs, CloudTrail changes and resource
# topology into hypotheses about the root cause.
#
# It replaces Amazon DevOps Guru here: DevOps Guru stopped onboarding new
# customers on 2026-10-29 (see reports/00-devops-guru).
#
# The Terraform AWS provider has no resource for it yet, so the group is a
# CloudFormation resource (AWS::AIOps::InvestigationGroup) managed from Terraform.

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
}

# The role the AI assistant uses to read telemetry while investigating.
data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["aiops.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:aiops:${local.region}:${local.account_id}:*"]
    }
  }
}

resource "aws_iam_role" "investigator" {
  name               = "${var.name}-investigator"
  assume_role_policy = data.aws_iam_policy_document.assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "investigator" {
  role       = aws_iam_role.investigator.name
  policy_arn = "arn:aws:iam::aws:policy/AIOpsAssistantPolicy"
}

# Lets CloudWatch alarms in this account and region open investigations.
data "aws_iam_policy_document" "group" {
  statement {
    actions   = ["aiops:CreateInvestigation", "aiops:CreateInvestigationEvent"]
    resources = ["*"]
    principals {
      type        = "Service"
      identifiers = ["aiops.alarms.cloudwatch.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*"]
    }
  }
}

# A new IAM role takes a few seconds to propagate; without this wait the
# investigation group can fail to create on the first apply.
resource "time_sleep" "role_propagation" {
  create_duration = "20s"
  depends_on      = [aws_iam_role_policy_attachment.investigator]
}

resource "aws_cloudformation_stack" "group" {
  name = var.name

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "CloudWatch investigation group for ${var.name}"
    Resources = {
      InvestigationGroup = {
        Type = "AWS::AIOps::InvestigationGroup"
        Properties = {
          Name                            = var.name
          RoleArn                         = aws_iam_role.investigator.arn
          RetentionInDays                 = var.retention_days
          IsCloudTrailEventHistoryEnabled = true
          InvestigationGroupPolicy        = data.aws_iam_policy_document.group.json
          Tags                            = [for k, v in var.tags : { Key = k, Value = v }]
        }
      }
    }
    Outputs = {
      Arn = { Value = { "Fn::GetAtt" = ["InvestigationGroup", "Arn"] } }
    }
  })

  tags       = var.tags
  depends_on = [time_sleep.role_propagation]
}

locals {
  group_arn = aws_cloudformation_stack.group.outputs["Arn"]
  # Alarm actions use the ".../investigation-group/<id>" form.
  alarm_action_arn = replace(local.group_arn, ":investigation-group:", ":investigation-group/")
}
