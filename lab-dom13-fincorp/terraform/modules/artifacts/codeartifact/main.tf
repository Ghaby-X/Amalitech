# A CodeArtifact domain with two npm repositories:
#
#   <repository_name>  <- what builds install from (the only endpoint clients see)
#        | upstream
#   <upstream_repository_name>  <- external connection to the public registry
#
# Every package a build pulls is fetched once from the public registry and
# kept in the domain, so builds keep working (and keep getting the exact same
# bytes) even if a version is unpublished or the public registry is down.

resource "aws_codeartifact_domain" "this" {
  domain = var.domain_name
  # Encrypts the packages stored in every repository of the domain.
  encryption_key = var.kms_key_arn

  tags = var.tags
}

resource "aws_codeartifact_repository" "public_proxy" {
  repository  = var.upstream_repository_name
  description = "Proxy for ${var.external_connection}. Not used by clients directly."
  domain      = aws_codeartifact_domain.this.domain

  external_connections {
    external_connection_name = var.external_connection
  }

  tags = var.tags
}

resource "aws_codeartifact_repository" "this" {
  repository  = var.repository_name
  description = "npm packages for ${var.domain_name} builds, proxied from ${var.external_connection}"
  domain      = aws_codeartifact_domain.this.domain

  upstream {
    repository_name = aws_codeartifact_repository.public_proxy.repository
  }

  tags = var.tags
}
