variable "name_prefix" {
  description = "Prefix for the role names (<prefix>-github-build, <prefix>-github-publish)."
  type        = string
}

variable "github_repository" {
  description = "GitHub repository allowed to assume the roles, as owner/name."
  type        = string
}

variable "default_branch" {
  description = "Branch whose push builds may assume the build role."
  type        = string
  default     = "main"
}

variable "publish_environments" {
  description = "GitHub environments whose jobs may assume the publish role. Restrict them to the default branch in the repository settings."
  type        = list(string)
}

variable "codeartifact_domain_arn" {
  description = "ARN of the CodeArtifact domain."
  type        = string
}

variable "codeartifact_repository_arn" {
  description = "ARN of the CodeArtifact repository builds install from."
  type        = string
}

variable "ecr_repository_arn" {
  description = "ARN of the ECR repository the publish role pushes to."
  type        = string
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}
