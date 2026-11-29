# Two IAM roles GitHub Actions assumes via OIDC - short-lived credentials per
# job, no AWS keys stored in GitHub:
#
#   build   - PR and main jobs: read packages from CodeArtifact. Nothing else,
#             so code from an unmerged PR can't push or change anything.
#   publish - only jobs in the protected GitHub environment (main only): read
#             packages, push to ECR and read the image's scan findings.

# The account's GitHub OIDC provider is shared across repos/labs, so it is
# looked up rather than owned by this stack.
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

locals {
  oidc = "token.actions.githubusercontent.com"

  # Exact subjects, no wildcards: other branches, forks and other repos in the
  # account can't assume either role.
  build_subjects = [
    "repo:${var.github_repository}:pull_request",
    "repo:${var.github_repository}:ref:refs/heads/${var.default_branch}",
  ]
  publish_subjects = [for env in var.publish_environments : "repo:${var.github_repository}:environment:${env}"]
}

data "aws_iam_policy_document" "trust" {
  for_each = {
    build   = local.build_subjects
    publish = local.publish_subjects
  }

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc}:sub"
      values   = each.value
    }
  }
}

# --- Shared: read from CodeArtifact ---

data "aws_iam_policy_document" "codeartifact_read" {
  statement {
    sid       = "CodeArtifactToken"
    actions   = ["codeartifact:GetAuthorizationToken"]
    resources = [var.codeartifact_domain_arn]
  }

  # GetAuthorizationToken mints the CodeArtifact token through STS; limit it
  # to CodeArtifact.
  statement {
    sid       = "CodeArtifactBearerToken"
    actions   = ["sts:GetServiceBearerToken"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "sts:AWSServiceName"
      values   = ["codeartifact.amazonaws.com"]
    }
  }

  # Only the repository builds install from; packages it proxies from its
  # upstream are served through it.
  statement {
    sid = "CodeArtifactRead"
    actions = [
      "codeartifact:GetRepositoryEndpoint",
      "codeartifact:ReadFromRepository",
    ]
    resources = [var.codeartifact_repository_arn]
  }
}

# --- Build role ---

resource "aws_iam_role" "build" {
  name                 = "${var.name_prefix}-github-build"
  description          = "GitHub Actions (${var.github_repository}) PR/main builds: read packages from CodeArtifact"
  assume_role_policy   = data.aws_iam_policy_document.trust["build"].json
  max_session_duration = 3600

  tags = var.tags
}

resource "aws_iam_role_policy" "build" {
  name   = "codeartifact-read"
  role   = aws_iam_role.build.id
  policy = data.aws_iam_policy_document.codeartifact_read.json
}

# --- Publish role ---

data "aws_iam_policy_document" "ecr_push" {
  statement {
    sid       = "EcrAuth"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "EcrPushAndScanResults"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImageScanFindings",
      "ecr:DescribeImages",
      "ecr:DescribeRepositories",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [var.ecr_repository_arn]
  }
}

resource "aws_iam_role" "publish" {
  name                 = "${var.name_prefix}-github-publish"
  description          = "GitHub Actions (${var.github_repository}) main publishes: read packages, push to ECR, read scan findings"
  assume_role_policy   = data.aws_iam_policy_document.trust["publish"].json
  max_session_duration = 3600

  tags = var.tags
}

resource "aws_iam_role_policy" "publish_codeartifact" {
  name   = "codeartifact-read"
  role   = aws_iam_role.publish.id
  policy = data.aws_iam_policy_document.codeartifact_read.json
}

resource "aws_iam_role_policy" "publish_ecr" {
  name   = "ecr-push"
  role   = aws_iam_role.publish.id
  policy = data.aws_iam_policy_document.ecr_push.json
}
