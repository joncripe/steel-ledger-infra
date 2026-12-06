output "vpc_id" {
  value = module.network.vpc_id
}

output "public_subnet_ids" {
  value = module.network.public_subnet_ids
}

output "api_security_group_id" {
  description = "Attach to the ECS service in TSL-18."
  value       = module.network.api_security_group_id
}

output "db_address" {
  value = module.database.address
}

output "db_master_user_secret_arn" {
  description = "Secrets Manager secret holding the DB admin credentials (managed by RDS)."
  value       = module.database.master_user_secret_arn
}

output "web_url" {
  description = "Where the dev web site is served."
  value       = "https://${local.web_domain}"
}

output "web_bucket_name" {
  description = "Bucket the built web app is uploaded to (by hand for now, TSL-46 later)."
  value       = module.web.bucket_name
}

output "web_distribution_id" {
  description = "CloudFront distribution ID, for clearing the cache after an upload."
  value       = module.web.distribution_id
}
