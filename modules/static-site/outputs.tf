output "bucket_name" {
  description = "Web bucket name. The web repo's deploy uploads the built app into it."
  value       = aws_s3_bucket.web.bucket
}

output "distribution_id" {
  description = "CloudFront distribution ID. A deploy invalidates the cache with it."
  value       = aws_cloudfront_distribution.web.id
}
