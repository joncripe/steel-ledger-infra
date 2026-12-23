output "web_distribution_id" {
  description = "Set as WEB_DISTRIBUTION_ID in the web repo's stage Environment."
  value       = module.web.distribution_id
}
