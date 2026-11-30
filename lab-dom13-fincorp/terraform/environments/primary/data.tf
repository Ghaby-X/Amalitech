data "aws_availability_zones" "available" {
  state = "available"
}

# The DR environment is applied first; its vault is the backup plan's copy
# destination.
data "terraform_remote_state" "dr" {
  backend = "s3"

  config = {
    bucket = "lab-dom13-tfstate-448049788660-eu-west-1"
    key    = "lab-dom13/dr/statefile"
    region = "eu-west-1"
  }
}

locals {
  name = "lab-dom13-${var.environment}"
  azs  = slice(data.aws_availability_zones.available.names, 0, 2)

  # The AWS Backup plan protects every resource with this tag.
  backup_selection_tag = { key = "backup-plan", value = "daily-cross-region" }
}
