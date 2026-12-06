output "group_arn" {
  description = "Investigation group ARN."
  value       = local.group_arn
}

output "alarm_action_arn" {
  description = "Alarm action that starts an investigation."
  value       = local.alarm_action_arn
}
