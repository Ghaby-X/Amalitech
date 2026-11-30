# A daily AWS Backup plan for every resource carrying the selection tag, with
# each recovery point copied to a vault in another region as soon as it
# completes.

resource "aws_backup_plan" "this" {
  name = var.name

  rule {
    rule_name         = "daily-with-cross-region-copy"
    target_vault_name = var.vault_name
    schedule          = var.schedule
    # Start within an hour of the scheduled time, finish within three.
    start_window      = 60
    completion_window = 180

    lifecycle {
      delete_after = var.retention_days
    }

    copy_action {
      destination_vault_arn = var.copy_destination_vault_arn

      lifecycle {
        delete_after = var.copy_retention_days
      }
    }

    recovery_point_tags = var.tags
  }

  tags = var.tags
}

# Tag-based selection: a new database is protected by tagging it, no change
# to the plan needed.
resource "aws_backup_selection" "this" {
  name         = "${var.name}-tagged"
  plan_id      = aws_backup_plan.this.id
  iam_role_arn = var.iam_role_arn
  resources    = ["*"]

  condition {
    string_equals {
      key   = "aws:ResourceTag/${var.selection_tag.key}"
      value = var.selection_tag.value
    }
  }
}
