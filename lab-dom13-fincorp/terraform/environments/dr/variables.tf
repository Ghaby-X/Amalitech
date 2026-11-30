variable "region" {
  type        = string
  default     = "eu-west-1"
  description = "DR region. The brief's us-west-2 is denied by an organization SCP in this account."
}

variable "environment" {
  type        = string
  default     = "sandbox"
  description = "Environment name - prefixes resource names"
}

variable "vpc_cidr_block" {
  type        = string
  default     = "10.131.0.0/16"
  description = "DR VPC CIDR - must not overlap the primary's, so the two could be peered later"
}

variable "private_subnet_cidr_blocks" {
  type        = list(string)
  default     = ["10.131.10.0/24", "10.131.11.0/24"]
  description = "Private subnets, one per AZ"
}

variable "vault_lock" {
  type = object({
    min_retention_days = number
    max_retention_days = number
  })
  default = {
    min_retention_days = 7
    max_retention_days = 35
  }
  description = "Vault Lock (governance mode) bounds for the DR vault. Copies must be kept at least min_retention_days."
}

variable "github_repository" {
  type        = string
  default     = "Ghaby-X/Amalitech"
  description = "Repository this stack's code lives in (tagging only)"
}
