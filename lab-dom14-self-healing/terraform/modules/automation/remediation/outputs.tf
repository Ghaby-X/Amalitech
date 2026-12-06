output "function_name" {
  description = "Remediation function."
  value       = module.function.function_name
}

output "log_group_name" {
  description = "Remediation log group."
  value       = module.function.log_group_name
}

output "event_rule_name" {
  description = "EventBridge rule."
  value       = aws_cloudwatch_event_rule.alarm.name
}
