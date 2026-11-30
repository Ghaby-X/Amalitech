# Preventive tagging policy for a "developer" role: EC2 instances can only be
# launched with a CostCenter tag whose value matches the allowed pattern, and
# the tag can't be removed afterwards.
#
# This account is a member of an AWS Organization and can't manage SCPs, so the
# rule is an explicit Deny in an IAM policy. An explicit Deny wins over any
# Allow, so it holds even if the role is later given broader permissions. The
# same statements as an SCP (enforced for every principal in the account) are
# in docs/tagging-policy.md.

locals {
  tag_key = var.required_tag_key
}

data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = var.trusted_principal_arns
    }
  }
}

resource "aws_iam_role" "developer" {
  name                 = "${var.name}-developer"
  description          = "Developer role: may launch EC2 instances only with a ${local.tag_key} tag"
  assume_role_policy   = data.aws_iam_policy_document.assume.json
  max_session_duration = 3600
  tags                 = var.tags
}

data "aws_iam_policy_document" "tag_policy" {
  # What a developer may do.
  statement {
    sid       = "Describe"
    actions   = ["ec2:Describe*"]
    resources = ["*"]
  }

  statement {
    sid       = "LaunchInstances"
    actions   = ["ec2:RunInstances"]
    resources = ["*"]
  }

  statement {
    sid       = "TagOnLaunch"
    actions   = ["ec2:CreateTags"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["RunInstances"]
    }
  }

  # The policy: explicit Denies.
  statement {
    sid       = "DenyLaunchWithout${local.tag_key}"
    effect    = "Deny"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:*:*:instance/*", "arn:aws:ec2:*:*:volume/*"]
    condition {
      test     = "Null"
      variable = "aws:RequestTag/${local.tag_key}"
      values   = ["true"]
    }
  }

  statement {
    sid       = "DenyInvalid${local.tag_key}Value"
    effect    = "Deny"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:*:*:instance/*", "arn:aws:ec2:*:*:volume/*"]
    condition {
      test     = "StringNotLike"
      variable = "aws:RequestTag/${local.tag_key}"
      values   = [var.allowed_value_pattern]
    }
  }

  statement {
    sid       = "DenyRemoving${local.tag_key}"
    effect    = "Deny"
    actions   = ["ec2:DeleteTags"]
    resources = ["*"]
    condition {
      test     = "ForAnyValue:StringEquals"
      variable = "aws:TagKeys"
      values   = [local.tag_key]
    }
  }
}

resource "aws_iam_policy" "tag_policy" {
  name        = "${var.name}-require-${lower(local.tag_key)}"
  description = "Tagging policy: EC2 launches must carry ${local.tag_key} (${var.allowed_value_pattern})"
  policy      = data.aws_iam_policy_document.tag_policy.json
  tags        = var.tags
}

resource "aws_iam_role_policy_attachment" "tag_policy" {
  role       = aws_iam_role.developer.name
  policy_arn = aws_iam_policy.tag_policy.arn
}
