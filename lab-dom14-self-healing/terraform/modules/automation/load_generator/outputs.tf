output "function_name" {
  description = "Load generator function."
  value       = module.function.function_name
}

output "schedule_name" {
  description = "Schedule (disable it to stop the traffic)."
  value       = aws_scheduler_schedule.this.name
}
