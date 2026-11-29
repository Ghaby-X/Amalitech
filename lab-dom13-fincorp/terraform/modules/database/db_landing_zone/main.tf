# Everything a PostgreSQL instance needs around it, minus the instance:
# subnet group, security groups and parameter group.
#
# The primary region launches its DB into this. The DR region has the same
# landing zone standing by (pilot light) - a restore only has to point at it,
# instead of building networking during an outage.

resource "aws_db_subnet_group" "this" {
  name        = var.name
  description = "Private subnets for ${var.name}"
  subnet_ids  = var.subnet_ids

  tags = var.tags
}

# --- Security groups ---

resource "aws_security_group" "db" {
  name        = "${var.name}-db"
  description = "PostgreSQL, only from the DB clients group"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-db" })
}

# Attached to whatever is allowed to query the DB (here: the db-probe Lambda).
resource "aws_security_group" "clients" {
  name        = "${var.name}-db-clients"
  description = "Clients of ${var.name}: PostgreSQL to the DB, HTTPS to the VPC endpoints"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-db-clients" })
}

resource "aws_vpc_security_group_ingress_rule" "db_from_clients" {
  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL from DB clients"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.clients.id
}

resource "aws_vpc_security_group_egress_rule" "clients_to_db" {
  security_group_id            = aws_security_group.clients.id
  description                  = "PostgreSQL to the DB"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.db.id
}

resource "aws_vpc_security_group_egress_rule" "clients_to_endpoints" {
  security_group_id            = aws_security_group.clients.id
  description                  = "HTTPS to the VPC interface endpoints (Secrets Manager)"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = var.endpoints_security_group_id
}

# --- Parameter group ---

# name_prefix, so create_before_destroy can create the replacement before
# deleting the old group (a parameter group change that needs a new group).
resource "aws_db_parameter_group" "this" {
  name_prefix = "${var.name}-"
  family      = var.parameter_group_family
  description = "${var.name}: TLS-only connections and connection auditing"

  # Reject unencrypted connections (already the default from PostgreSQL 15,
  # set explicitly so it can't drift).
  # Static parameter: RDS records it as pending-reboot, so declare that to
  # avoid a permanent diff.
  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot"
  }

  # From PostgreSQL 18 this takes the connection stages to log rather than on/off.
  parameter {
    name  = "log_connections"
    value = "receipt,authentication,authorization"
  }

  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  tags = var.tags

  lifecycle {
    create_before_destroy = true
  }
}
