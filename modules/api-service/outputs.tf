output "url" {
  description = "Where the API is served."
  value       = "https://${var.domain_name}"

  depends_on = [aws_apigatewayv2_api_mapping.api, aws_route53_record.api]
}
