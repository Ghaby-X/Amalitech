output "rule_names" {
  description = "Config rule names."
  value = [
    aws_config_config_rule.ebs_unattached.name,
    aws_config_config_rule.eip_unattached.name,
    aws_config_config_rule.required_tags.name,
  ]
}
