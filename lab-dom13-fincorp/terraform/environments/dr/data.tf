data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name = "lab-dom13-${var.environment}-dr"
  azs  = slice(data.aws_availability_zones.available.names, 0, 2)
}
