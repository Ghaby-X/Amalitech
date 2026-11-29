# IAM role AWS Backup assumes to run backup, copy and/or restore jobs, using
# the AWS-managed service policies (kept current by AWS as services are added).

data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["backup.amazonaws.com"]
    }
  }
}

data "aws_partition" "current" {}

locals {
  managed_policies = merge(
    var.allow_backup ? { backup = "AWSBackupServiceRolePolicyForBackup" } : {},
    var.allow_restore ? { restore = "AWSBackupServiceRolePolicyForRestores" } : {},
  )
}

resource "aws_iam_role" "this" {
  name               = var.name
  description        = var.description
  assume_role_policy = data.aws_iam_policy_document.trust.json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = local.managed_policies

  role       = aws_iam_role.this.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/${each.value}"
}
