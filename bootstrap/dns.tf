# See docs/adr/0011-dns-and-static-web-hosting.md

locals {
  domain = "steelledger.app"

  env_subzones = toset(["dev", "stage"])
}

# --- Apex zone ---------------------------------------------------------------

# See docs/adr/0011-dns-and-static-web-hosting.md
import {
  to = aws_route53_zone.apex
  id = "Z02918841U3NCX8KZQ1UQ"
}

resource "aws_route53_zone" "apex" {
  #checkov:skip=CKV2_AWS_38:No DNSSEC yet. It needs a KMS signing key (~$1/mo) and a DS record at the registry; losing or mis-rotating the key takes the whole domain offline. Revisit before prod has real users (ADR 0011).
  #checkov:skip=CKV2_AWS_39:No query logging. It bills per query to CloudWatch and nothing reads it. Revisit with real users (ADR 0011).
  name = local.domain

  # See docs/gotchas.md
  comment = "HostedZone created by Route53 Registrar"

  lifecycle {
    prevent_destroy = true
  }

  tags = {
    Project   = "steel-ledger"
    ManagedBy = "terraform"
  }
}

# CAA
resource "aws_route53_record" "apex_caa" {
  zone_id = aws_route53_zone.apex.zone_id
  name    = local.domain
  type    = "CAA"
  ttl     = 3600
  records = [
    "0 issue \"amazon.com\"",
    "0 issue \"amazontrust.com\"",
    "0 issue \"awstrust.com\"",
    "0 issue \"amazonaws.com\"",
  ]
}

# --- Env subzones ------------------------------------------------------------

resource "aws_route53_zone" "env" {
  #checkov:skip=CKV2_AWS_38:No DNSSEC, same reason as the apex zone (ADR 0011).
  #checkov:skip=CKV2_AWS_39:No query logging, same reason as the apex zone (ADR 0011).
  for_each = local.env_subzones

  name    = "${each.key}.${local.domain}"
  comment = "steel-ledger ${each.key}: records written by CI (steel-ledger-${each.key}-apply)"

  tags = {
    Project     = "steel-ledger"
    Environment = each.key
    ManagedBy   = "terraform"
  }
}

# Delegation
resource "aws_route53_record" "env_delegation" {
  for_each = aws_route53_zone.env

  zone_id = aws_route53_zone.apex.zone_id
  name    = each.value.name
  type    = "NS"
  ttl     = 3600
  records = each.value.name_servers
}

# --- Registration ------------------------------------------------------------

import {
  to = aws_route53domains_registered_domain.this
  id = "steelledger.app"
}

resource "aws_route53domains_registered_domain" "this" {
  domain_name = local.domain

  auto_renew = true

  transfer_lock = true

  admin_privacy      = true
  registrant_privacy = true
  tech_privacy       = true
  billing_privacy    = true

  lifecycle {
    prevent_destroy = true
  }
}
