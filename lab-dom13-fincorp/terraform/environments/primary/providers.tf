terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.74"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.8"
    }
  }

  # Bucket created by ../../bootstrap (`terraform output backend_config`).
  backend "s3" {
    bucket       = "lab-dom13-tfstate-448049788660-eu-west-1"
    key          = "lab-dom13/primary/statefile"
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true
  }

  required_version = ">= 1.15.8"
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = "lab-dom13-fincorp"
      Environment = var.environment
      Role        = "primary"
      ManagedBy   = "Terraform"
      Repository  = var.github_repository
    }
  }
}
