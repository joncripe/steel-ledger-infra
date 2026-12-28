# See docs/adr/0010-vpc-no-nat-and-rds.md

locals {
  port = 5432

  log_exports = ["postgresql", "upgrade"]
}

# --- Network access ----------------------------------------------------------

resource "aws_db_subnet_group" "this" {
  name        = var.name
  description = "Private subnets for ${var.name} Postgres"
  subnet_ids  = var.subnet_ids

  tags = { Name = var.name }
}

resource "aws_security_group" "db" {
  name        = "${var.name}-db"
  description = "Postgres for ${var.name}: inbound 5432 from the API only"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-db" }
}

resource "aws_vpc_security_group_ingress_rule" "postgres" {
  for_each = var.allowed_security_groups

  security_group_id            = aws_security_group.db.id
  description                  = "Postgres from ${each.key}"
  referenced_security_group_id = each.value
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port

  tags = { Name = "${var.name}-db-from-${each.key}" }
}

# --- Postgres settings -------------------------------------------------------

resource "aws_db_parameter_group" "this" {
  name_prefix = "${var.name}-"
  family      = "postgres${var.engine_version}"
  description = "Postgres ${var.engine_version} settings for ${var.name}"

  # See docs/gotchas.md
  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot"
  }

  # See docs/adr/0010-vpc-no-nat-and-rds.md

  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }

  parameter {
    name  = "log_parameter_max_length"
    value = "0"
  }

  tags = { Name = var.name }

  # See docs/gotchas.md
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudwatch_log_group" "this" {
  #checkov:skip=CKV_AWS_158:Default CloudWatch encryption is enough for slow-query and upgrade logs; a KMS key adds cost and a key policy for a solo project.
  #checkov:skip=CKV_AWS_338:Short retention on purpose: these logs are for debugging, not audit, and storage bills per GB. Set per environment.
  for_each = toset(local.log_exports)

  name              = "/aws/rds/instance/${var.name}/${each.key}"
  retention_in_days = var.log_retention_days
}

# --- The database ------------------------------------------------------------

resource "aws_db_instance" "this" {
  #checkov:skip=CKV_AWS_157:Multi-AZ is a variable (multi_az). Off in dev to halve the cost; turn on in prod once it has real users (ADR 0010).
  #checkov:skip=CKV_AWS_118:No enhanced monitoring: it needs its own IAM role and bills CloudWatch per instance. Performance Insights covers dev and early prod.
  #checkov:skip=CKV_AWS_354:Performance Insights uses the AWS-managed key. A customer-managed KMS key adds cost and a key policy without changing who can read it.
  #checkov:skip=CKV_AWS_293:Deletion protection is a variable, on by default. Only dev turns it off so its throwaway DB can be torn down cleanly.
  #checkov:skip=CKV2_AWS_30:No statement logging (log_statement) on purpose: it writes CREATE ROLE passwords in plain text. Slow queries are logged without their values instead.
  identifier = var.name

  engine                     = "postgres"
  engine_version             = var.engine_version
  auto_minor_version_upgrade = true

  # See docs/gotchas.md
  allow_major_version_upgrade = true
  instance_class              = var.instance_class
  parameter_group_name        = aws_db_parameter_group.this.name

  db_name                             = var.db_name
  username                            = var.master_username
  manage_master_user_password         = true
  iam_database_authentication_enabled = true

  storage_type      = "gp3"
  allocated_storage = var.allocated_storage_gb
  storage_encrypted = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  port                   = local.port
  multi_az               = var.multi_az
  ca_cert_identifier     = "rds-ca-rsa2048-g1"

  backup_retention_period   = var.backup_retention_days
  copy_tags_to_snapshot     = true
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name}-final"
  apply_immediately         = var.apply_immediately

  performance_insights_enabled          = true
  performance_insights_retention_period = 7

  enabled_cloudwatch_logs_exports = local.log_exports

  tags = { Name = var.name }

  depends_on = [aws_cloudwatch_log_group.this]
}
