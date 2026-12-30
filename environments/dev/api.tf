data "aws_caller_identity" "current" {}

module "api" {
  source = "../../modules/api-service"

  name              = "steel-ledger-dev"
  vpc_id            = module.network.vpc_id
  subnet_ids        = module.network.public_subnet_ids
  security_group_id = module.network.api_security_group_id
  domain_name       = "api.dev.steelledger.app"
  zone_id           = data.aws_route53_zone.web.zone_id

  # See docs/adr/0014-api-hosting.md
  first_image_tag = "6b53793c471f95d43014ff34f955347ef811e29b"

  permissions_boundary_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/steel-ledger-dev-api-boundary"

  database = {
    address           = module.database.address
    port              = module.database.port
    name              = module.database.db_name
    secret_arn        = module.database.master_user_secret_arn
    security_group_id = module.database.security_group_id
  }
}
