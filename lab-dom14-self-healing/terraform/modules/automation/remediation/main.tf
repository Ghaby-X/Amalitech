# Alarm -> EventBridge -> Lambda -> SSM Run Command / Auto Scaling.

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
}

data "aws_iam_policy_document" "remediation" {
  statement {
    sid       = "RunShellScriptOnTheWebTierOnly"
    actions   = ["ssm:SendCommand"]
    resources = ["arn:aws:ec2:${local.region}:${local.account_id}:instance/*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Service"
      values   = [var.service_tag_value]
    }
  }

  statement {
    sid       = "TheRunShellScriptDocument"
    actions   = ["ssm:SendCommand"]
    resources = ["arn:aws:ssm:${local.region}::document/AWS-RunShellScript"]
  }

  statement {
    sid       = "ReadCommandResults"
    actions   = ["ssm:GetCommandInvocation", "ssm:ListCommandInvocations"]
    resources = ["*"]
  }

  statement {
    sid       = "DescribeGroup"
    actions   = ["autoscaling:DescribeAutoScalingGroups"]
    resources = ["*"]
  }

  statement {
    sid       = "ScaleOut"
    actions   = ["autoscaling:SetDesiredCapacity"]
    resources = [var.asg_arn]
  }
}

module "function" {
  source = "../python_lambda"

  name          = var.name
  description   = "Self-healing: restarts the web service (SSM) and scales the ASG out on alarm"
  source_file   = var.source_file
  handler       = "remediation.handler"
  policy_json   = data.aws_iam_policy_document.remediation.json
  attach_policy = true
  timeout       = 300
  kms_key_arn   = var.kms_key_arn
  environment = {
    ASG_NAME       = var.asg_name
    SERVICE_NAME   = "techstream-web"
    CPU_ALARM_NAME = var.cpu_alarm_name
  }
  tags = var.tags
}

resource "aws_cloudwatch_event_rule" "alarm" {
  name        = var.name
  description = "Web tier alarms entering ALARM -> automated remediation"

  event_pattern = jsonencode({
    source        = ["aws.cloudwatch"]
    "detail-type" = ["CloudWatch Alarm State Change"]
    resources     = var.trigger_alarm_arns
    detail = {
      state = { value = ["ALARM"] }
    }
  })

  tags = var.tags
}

resource "aws_cloudwatch_event_target" "lambda" {
  rule = aws_cloudwatch_event_rule.alarm.name
  arn  = module.function.function_arn

  retry_policy {
    maximum_retry_attempts       = 2
    maximum_event_age_in_seconds = 600
  }
}

resource "aws_lambda_permission" "events" {
  statement_id  = "AllowEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = module.function.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.alarm.arn
}
