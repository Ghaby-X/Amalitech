variable "region" {
  type        = string
  default     = "us-east-1"
  description = "Primary region"
}

variable "environment" {
  type        = string
  default     = "sandbox"
  description = "Environment name - prefixes resource names"
}

# Networking
variable "vpc_cidr_block" {
  type        = string
  default     = "10.130.0.0/16"
  description = "Primary VPC CIDR"
}

variable "private_subnet_cidr_blocks" {
  type        = list(string)
  default     = ["10.130.10.0/24", "10.130.11.0/24"]
  description = "Private subnets, one per AZ"
}

# Database
variable "db_instance_class" {
  type        = string
  default     = "db.t4g.micro"
  description = "Instance class of the primary DB"
}

variable "db_deletion_protection" {
  type        = bool
  default     = true
  description = "Deletion protection on the primary DB. The DR drill turns it off on purpose before deleting the DB."
}

# Backup
variable "backup_retention_days" {
  type        = number
  default     = 7
  description = "Days daily recovery points are kept, in both regions (must sit inside the DR vault's lock bounds)"
}

# Artifacts
variable "ecr_keep_image_count" {
  type        = number
  default     = 10
  description = "Images the ECR lifecycle policy keeps"
}

# CI
variable "github_repository" {
  type        = string
  default     = "Ghaby-X/Amalitech"
  description = "GitHub repository (owner/name) whose Actions workflow builds and publishes the image"
}

variable "github_publish_environment" {
  type        = string
  default     = "fincorp"
  description = "GitHub environment the publish job runs in - restrict it to main in the repository settings"
}
