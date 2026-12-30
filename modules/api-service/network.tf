# See docs/adr/0010-vpc-no-nat-and-rds.md

resource "aws_security_group" "vpc_link" {
  name        = "${local.api_name}-vpc-link"
  description = "API Gateway VPC link for ${local.api_name}: outbound to the API only"
  vpc_id      = var.vpc_id

  tags = { Name = "${local.api_name}-vpc-link" }
}

resource "aws_vpc_security_group_egress_rule" "vpc_link_to_api" {
  security_group_id            = aws_security_group.vpc_link.id
  description                  = "To the API tasks"
  referenced_security_group_id = var.security_group_id
  ip_protocol                  = "tcp"
  from_port                    = local.container_port
  to_port                      = local.container_port

  tags = { Name = "${local.api_name}-vpc-link-to-api" }
}

resource "aws_vpc_security_group_ingress_rule" "api_from_vpc_link" {
  security_group_id            = var.security_group_id
  description                  = "From the API Gateway VPC link"
  referenced_security_group_id = aws_security_group.vpc_link.id
  ip_protocol                  = "tcp"
  from_port                    = local.container_port
  to_port                      = local.container_port

  tags = { Name = "${local.api_name}-from-vpc-link" }
}

resource "aws_vpc_security_group_egress_rule" "api_https" {
  security_group_id = var.security_group_id
  description       = "HTTPS to AWS services and sign-in providers"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443

  tags = { Name = "${local.api_name}-https" }
}

resource "aws_vpc_security_group_egress_rule" "api_to_database" {
  security_group_id            = var.security_group_id
  description                  = "To Postgres"
  referenced_security_group_id = var.database.security_group_id
  ip_protocol                  = "tcp"
  from_port                    = var.database.port
  to_port                      = var.database.port

  tags = { Name = "${local.api_name}-to-database" }
}
