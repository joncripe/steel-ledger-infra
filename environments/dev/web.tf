# dev web site hosting: https://dev.steelledger.app

data "aws_route53_zone" "web" {
  name         = "dev.steelledger.app" # made in bootstrap/dns.tf
  private_zone = false
}

module "web" {
  source = "../../modules/static-site"

  name         = "steel-ledger-dev"
  zone_id      = data.aws_route53_zone.web.zone_id
  domain_names = ["dev.steelledger.app"]
}

# Resources moved from this root into the module.
moved {
  from = aws_acm_certificate.web
  to   = module.web.aws_acm_certificate.web
}

moved {
  from = aws_acm_certificate_validation.web
  to   = module.web.aws_acm_certificate_validation.web
}

moved {
  from = aws_route53_record.web_cert_validation
  to   = module.web.aws_route53_record.cert_validation
}

moved {
  from = aws_route53_record.web["A"]
  to   = module.web.aws_route53_record.alias["dev.steelledger.app/A"]
}

moved {
  from = aws_route53_record.web["AAAA"]
  to   = module.web.aws_route53_record.alias["dev.steelledger.app/AAAA"]
}
