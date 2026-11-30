output "alb_dns_name" {
  description = "Load balancer DNS name."
  value       = aws_lb.this.dns_name
}

output "asg_name" {
  description = "Auto Scaling group name."
  value       = aws_autoscaling_group.this.name
}

output "instance_types" {
  description = "Instance types in the Mixed Instances Policy."
  value       = var.instance_types
}
