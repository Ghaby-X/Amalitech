# Steady synthetic traffic: a Lambda that runs every minute for ~50 seconds.

data "aws_caller_identity" "current" {}

module "function" {
  source = "../python_lambda"

  name        = var.name
  description = "Synthetic traffic for the Golden Signals"
  source_file = var.source_file
  handler     = "load_generator.handler"
  timeout     = 70
  kms_key_arn = var.kms_key_arn
  environment = {
    TARGET_URL          = var.target_url
    REQUESTS_PER_SECOND = tostring(var.requests_per_second)
    DURATION_SECONDS    = "50"
  }
  tags = var.tags
}

data "aws_iam_policy_document" "scheduler_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "scheduler" {
  name               = "${var.name}-scheduler"
  assume_role_policy = data.aws_iam_policy_document.scheduler_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy" "scheduler" {
  name = "invoke"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "lambda:InvokeFunction", Resource = module.function.function_arn }]
  })
}

resource "aws_scheduler_schedule" "this" {
  name                = var.name
  schedule_expression = "rate(1 minute)"
  description         = "Synthetic traffic every minute"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = module.function.function_arn
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({})
  }
}
