variable "domain_name" {
  description = "Name of the CodeArtifact domain."
  type        = string
}

variable "repository_name" {
  description = "Repository builds install from."
  type        = string
}

variable "upstream_repository_name" {
  description = "Repository holding the external connection; upstream of repository_name."
  type        = string
}

variable "external_connection" {
  description = "Public registry the upstream repository proxies, e.g. public:npmjs or public:pypi."
  type        = string
  default     = "public:npmjs"
}

variable "kms_key_arn" {
  description = "Customer-managed KMS key encrypting the domain's assets."
  type        = string
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}
