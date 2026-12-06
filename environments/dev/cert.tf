# TLS certificate for the dev web site (TSL-43), proven through DNS.
#
# dev's DNS zone lives in bootstrap/ (dns.tf). This root can't read that
# state (ADR 0008), so it finds the zone by name instead.

locals {
  zone_name  = "dev.steelledger.app" # the subzone made in bootstrap/dns.tf
  web_domain = local.zone_name       # the web site's hostname; the zone's name itself, since dev has no "www"
}

data "aws_route53_zone" "dev" {
  name         = local.zone_name
  private_zone = false
}

resource "aws_acm_certificate" "web" {
  domain_name       = local.web_domain
  validation_method = "DNS"

  # A replacement cert has to exist before the old one is removed, or the
  # site would have no cert for a moment.
  lifecycle {
    create_before_destroy = true
  }
}

# ACM proves we own the name by asking for a special CNAME record in the
# zone. Terraform creates it, so no one has to click anything.
resource "aws_route53_record" "web_cert_validation" {
  for_each = {
    for o in aws_acm_certificate.web.domain_validation_options : o.domain_name => {
      name   = o.resource_record_name
      type   = o.resource_record_type
      record = o.resource_record_value
    }
  }

  zone_id         = data.aws_route53_zone.dev.zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 60
  allow_overwrite = true # a retry after a failed run can reuse the same record
}

# Waits until ACM has seen the record and issued the cert. Anything that
# uses this resource's ARN (not the cert's) waits for issuance too.
resource "aws_acm_certificate_validation" "web" {
  certificate_arn         = aws_acm_certificate.web.arn
  validation_record_fqdns = [for r in aws_route53_record.web_cert_validation : r.fqdn]
}
