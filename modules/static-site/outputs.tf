output "bucket_name" {
  description = "Web bucket name. The web repo's deploy (TSL-46) syncs the built app into it."
  value       = aws_s3_bucket.web.bucket
}

output "distribution_id" {
  description = "CloudFront distribution ID. A deploy invalidates the cache with it."
  value       = aws_cloudfront_distribution.web.id
}

output "distribution_domain_name" {
  description = "The distribution's own address (xxxx.cloudfront.net). DNS alias records point at it."
  value       = aws_cloudfront_distribution.web.domain_name
}

output "distribution_hosted_zone_id" {
  description = "CloudFront's fixed hosted zone ID, which Route 53 alias records need alongside the domain name."
  value       = aws_cloudfront_distribution.web.hosted_zone_id
}
