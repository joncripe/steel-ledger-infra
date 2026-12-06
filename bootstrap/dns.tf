# DNS for steelledger.app (TSL-43, ADR 0011).
#
#   apex zone   - steelledger.app. Route 53 Domains created it when the
#                 domain was bought (TSL-55); imported here, never recreated.
#                 prod's records live in it.
#   env subzones - dev.steelledger.app (stage.steelledger.app later). Each is
#                 its own hosted zone, delegated from the apex by an NS
#                 record, so an env's apply role can be limited to "this one
#                 zone" by ARN (ci-policies.tf).
#   registration - the domain itself (auto-renew, transfer lock, privacy).
#
# Lives in bootstrap/ because zones are shared, long-lived foundations: an
# env's apply role can write records inside its own subzone, and no CI role
# can create, delete or re-delegate any zone (guardrails in ci-policies.tf). Changes here are applied by hand.

locals {
  domain = "steelledger.app"

  # Envs that get their own delegated subzone. stage joins when it joins
  # infra_envs (ci-policies.tf); until then it'd be $0.50/mo for nothing.
  # prod has no subzone: it uses the apex zone itself.
  env_subzones = toset(["dev"])
}

# --- Apex zone ---------------------------------------------------------------

# Adopt the zone Route 53 Domains already made. The domain's registration
# points at this zone's 4 name servers, so recreating it would take the
# whole domain offline until the registration was updated by hand.
import {
  to = aws_route53_zone.apex
  id = "Z02918841U3NCX8KZQ1UQ"
}

resource "aws_route53_zone" "apex" {
  #checkov:skip=CKV2_AWS_38:No DNSSEC yet. It needs a KMS signing key (~$1/mo) and a DS record at the registry; losing or mis-rotating the key takes the whole domain offline. Revisit before prod has real users (ADR 0011).
  #checkov:skip=CKV2_AWS_39:No query logging. It bills per query to CloudWatch and nothing reads it. Revisit with real users (ADR 0011).
  name = local.domain

  # Keep the comment the registrar set; the provider's default ("Managed by
  # Terraform") would show up as a change on import.
  comment = "HostedZone created by Route53 Registrar"

  lifecycle {
    prevent_destroy = true
  }

  tags = {
    Project   = "steel-ledger"
    ManagedBy = "terraform"
  }
}

# CAA: which certificate authorities may issue certs for this domain. Without
# it any CA could, so a mistake or attack at one of them could produce a
# valid cert for steelledger.app. ACM uses these four names. Subzones
# (dev.steelledger.app, ...) have none of their own, so CAs fall back to this
# record.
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

# Delegation: tells the internet "for anything under dev.steelledger.app,
# ask these name servers instead". Without it the subzone exists but
# nobody can find it.
resource "aws_route53_record" "env_delegation" {
  for_each = aws_route53_zone.env

  zone_id = aws_route53_zone.apex.zone_id
  name    = each.value.name
  type    = "NS"
  ttl     = 3600 # 1h: short enough to fix a mistake the same day
  records = each.value.name_servers
}

# --- Registration ------------------------------------------------------------

# The domain registration itself. This resource doesn't register or pay for
# anything: it adopts the existing registration and keeps its settings
# pinned, so a console click that turns off auto-renew shows up as drift in
# the next bootstrap plan. Removing it from code only drops it from state.
import {
  to = aws_route53domains_registered_domain.this
  id = "steelledger.app"
}

resource "aws_route53domains_registered_domain" "this" {
  domain_name = local.domain

  # Losing the domain is the one mistake that can't be undone: someone
  # else can buy it the day it lapses.
  auto_renew = true

  # Registrar lock: the domain can't be moved to another registrar until
  # this is turned off here first. Off today; this turns it on.
  transfer_lock = true

  # Keep contact details out of public WHOIS.
  admin_privacy      = true
  registrant_privacy = true
  tech_privacy       = true
  billing_privacy    = true

  # No name_server block: the registration keeps pointing at the apex
  # zone's name servers, which Route 53 Domains set at purchase.

  lifecycle {
    prevent_destroy = true
  }
}
