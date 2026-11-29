output "build_role_arn" {
  description = "Role PR and main build jobs assume."
  value       = aws_iam_role.build.arn
}

output "publish_role_arn" {
  description = "Role the publish job (protected environment) assumes."
  value       = aws_iam_role.publish.arn
}
