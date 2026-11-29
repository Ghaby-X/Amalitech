output "domain_name" {
  description = "Name of the CodeArtifact domain."
  value       = aws_codeartifact_domain.this.domain
}

output "domain_owner" {
  description = "Account that owns the domain - the --domain-owner of CodeArtifact CLI calls."
  value       = aws_codeartifact_domain.this.owner
}

output "domain_arn" {
  description = "ARN of the CodeArtifact domain."
  value       = aws_codeartifact_domain.this.arn
}

output "repository_name" {
  description = "Repository builds install from."
  value       = aws_codeartifact_repository.this.repository
}

output "repository_arn" {
  description = "ARN of the repository builds install from."
  value       = aws_codeartifact_repository.this.arn
}

output "upstream_repository_arn" {
  description = "ARN of the repository holding the external connection."
  value       = aws_codeartifact_repository.public_proxy.arn
}
