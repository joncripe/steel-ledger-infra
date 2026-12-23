# stage web site hosting: https://stage.steelledger.app

data "aws_route53_zone" "web" {
  name         = "stage.steelledger.app" # made in bootstrap/dns.tf
  private_zone = false
}

module "web" {
  source = "../../modules/static-site"

  name         = "steel-ledger-stage"
  zone_id      = data.aws_route53_zone.web.zone_id
  domain_names = ["stage.steelledger.app"]
}
