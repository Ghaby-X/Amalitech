output "dashboard_name" {
  description = "Golden Signals dashboard."
  value       = aws_cloudwatch_dashboard.golden_signals.dashboard_name
}

output "error_rate_alarm_name" {
  description = "Error-rate alarm (remediation trigger)."
  value       = aws_cloudwatch_metric_alarm.error_rate.alarm_name
}

output "error_rate_alarm_arn" {
  description = "Error-rate alarm ARN."
  value       = aws_cloudwatch_metric_alarm.error_rate.arn
}

output "cpu_alarm_name" {
  description = "CPU saturation alarm (remediation trigger)."
  value       = aws_cloudwatch_metric_alarm.cpu_saturated.alarm_name
}

output "cpu_alarm_arn" {
  description = "CPU saturation alarm ARN."
  value       = aws_cloudwatch_metric_alarm.cpu_saturated.arn
}

output "escalation_topic_arn" {
  description = "Topic that pages an engineer."
  value       = aws_sns_topic.escalation.arn
}
