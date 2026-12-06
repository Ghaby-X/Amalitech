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

  # Bucket created by ../../bootstrap.
  backend "s3" {
    bucket       = "lab-dom14-tfstate-448049788660-eu-north-1"
    key          = "lab-dom14-self-healing/sandbox/statefile"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }

  required_version = ">= 1.15.8"
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}
