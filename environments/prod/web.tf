# prod web site hosting: https://steelledger.app

data "aws_route53_zone" "web" {
  name         = "steelledger.app" # made in bootstrap/dns.tf
  private_zone = false
}

module "web" {
  source = "../../modules/static-site"

  name         = "steel-ledger-prod"
  zone_id      = data.aws_route53_zone.web.zone_id
  domain_names = ["steelledger.app", "www.steelledger.app"]
}
