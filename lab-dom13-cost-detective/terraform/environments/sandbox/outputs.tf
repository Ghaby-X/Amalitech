output "region" {
  description = "Sandbox region."
  value       = var.region
}

output "alb_url" {
  description = "Demo app (refresh to see On-Demand and Spot instances answer)."
  value       = "http://${module.web.alb_dns_name}"
}

output "asg_name" {
  description = "Auto Scaling group with the Mixed Instances Policy."
  value       = module.web.asg_name
}

output "asg_instance_types" {
  description = "Instance types in the Mixed Instances Policy."
  value       = module.web.instance_types
}

output "private_subnet_ids" {
  description = "Private subnets (seed-waste.sh launches the idle instance here)."
  value       = module.vpc.private_subnet_ids
}

output "budget_name" {
  description = "Budget name."
  value       = module.budget.budget_name
}

output "config_rule_names" {
  description = "AWS Config rules."
  value       = module.config_rules.rule_names
}

output "developer_role_arn" {
  description = "Role used by scripts/tag-policy-demo.sh."
  value       = module.tag_enforcement.developer_role_arn
}

output "ebs_gc_function_name" {
  description = "Scheduled EBS garbage collector."
  value       = module.ebs_gc.function_name
}
