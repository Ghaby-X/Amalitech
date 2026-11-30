output "developer_role_arn" {
  description = "Role to assume for the tag policy demo."
  value       = aws_iam_role.developer.arn
}

output "policy_arn" {
  description = "The tagging policy."
  value       = aws_iam_policy.tag_policy.arn
}
