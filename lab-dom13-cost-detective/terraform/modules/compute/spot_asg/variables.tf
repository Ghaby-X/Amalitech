variable "name" {
  description = "Name prefix."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID."
  type        = string
}

variable "public_subnet_ids" {
  description = "Subnets for the load balancer."
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Subnets for the instances. One per AZ - each AZ adds Spot capacity pools."
  type        = list(string)
}

variable "instance_types" {
  description = "Interchangeable Graviton types. The more types, the more Spot pools to draw from and the fewer interruptions."
  type        = list(string)
  default     = ["t4g.small", "c6g.medium", "c7g.medium", "m6g.medium", "m7g.medium"]
}

variable "on_demand_base_capacity" {
  description = "Instances that are always On-Demand: the floor that survives a Spot interruption."
  type        = number
  default     = 1
}

variable "on_demand_percentage_above_base" {
  description = "Share of capacity above the base that is On-Demand (0 = everything above the base is Spot)."
  type        = number
  default     = 0
}

variable "min_size" {
  description = "ASG minimum size."
  type        = number
  default     = 1
}

variable "desired_capacity" {
  description = "ASG desired capacity."
  type        = number
  default     = 3
}

variable "max_size" {
  description = "ASG maximum size."
  type        = number
  default     = 6
}

variable "target_cpu_utilization" {
  description = "Target average CPU for the target-tracking scaling policy."
  type        = number
  default     = 50
}

variable "allowed_ingress_cidrs" {
  description = "CIDRs allowed to reach the load balancer on port 80."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "cost_center" {
  description = "CostCenter tag put on every instance and volume the ASG launches."
  type        = string
}

variable "tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}
