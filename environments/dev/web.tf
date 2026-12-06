# dev web site (TSL-43): private bucket + CloudFront, served at
# https://dev.steelledger.app. The page itself is uploaded separately: by
# hand once for now, then by the web repo's deploy (TSL-46).

module "web" {
  source = "../../modules/static-site"

  name         = "steel-ledger-dev" # bucket becomes steel-ledger-dev-web, as the CI role requires
  domain_names = [local.web_domain]

  # The validation resource's ARN, not the cert's: CloudFront waits until
  # ACM has actually issued the certificate.
  certificate_arn = aws_acm_certificate_validation.web.certificate_arn
}

# Points the hostname at CloudFront. An "alias" record is a Route 53 record
# that targets an AWS resource directly. A is for IPv4 and AAAA for IPv6;
# the distribution answers on both.
resource "aws_route53_record" "web" {
  for_each = toset(["A", "AAAA"])

  zone_id = data.aws_route53_zone.dev.zone_id
  name    = local.web_domain
  type    = each.key

  alias {
    name                   = module.web.distribution_domain_name
    zone_id                = module.web.distribution_hosted_zone_id
    evaluate_target_health = false # CloudFront has no health to evaluate
  }
}
