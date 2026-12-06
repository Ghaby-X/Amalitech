output "region" {
  description = "Sandbox region."
  value       = var.region
}

output "app_url" {
  description = "Application URL."
  value       = "http://${module.web.alb_dns_name}"
}

output "asg_name" {
  description = "Web tier Auto Scaling group."
  value       = module.web.asg_name
}

output "dashboard_url" {
  description = "Golden Signals dashboard."
  value       = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#dashboards/dashboard/${module.signals.dashboard_name}"
}

output "error_rate_alarm" {
  description = "Error-rate alarm."
  value       = module.signals.error_rate_alarm_name
}

output "remediation_function" {
  description = "Remediation Lambda."
  value       = module.remediation.function_name
}

output "remediation_log_group" {
  description = "Remediation Lambda log group."
  value       = module.remediation.log_group_name
}

output "traffic_schedule" {
  description = "Synthetic traffic schedule."
  value       = module.traffic.schedule_name
}

output "investigation_group_arn" {
  description = "CloudWatch investigation group."
  value       = module.investigations.group_arn
}
