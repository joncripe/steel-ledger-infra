output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "Public subnet IDs, one per AZ (API tasks and the gateway's VPC link)."
  value       = [for s in aws_subnet.public : s.id]
}

output "private_subnet_ids" {
  description = "Private subnet IDs, one per AZ (database)."
  value       = [for s in aws_subnet.private : s.id]
}

output "api_security_group_id" {
  description = "Security group the API tasks attach to."
  value       = aws_security_group.api.id
}
