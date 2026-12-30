variable "name" {
  description = "Name prefix, e.g. \"steel-ledger-dev\". The CI roles (bootstrap/api-permissions.tf) expect steel-ledger-<env>."
  type        = string
}

variable "vpc_id" {
  description = "VPC the API runs in."
  type        = string
}

variable "subnet_ids" {
  description = "Public subnets for the tasks and the VPC link. API Gateway supports most, but not all, zones."
  type        = list(string)
}

variable "security_group_id" {
  description = "Security group the tasks attach to. This module adds its rules."
  type        = string
}

variable "database" {
  description = "Where the API's Postgres is, and the RDS-managed secret holding its username and password."
  type = object({
    address           = string
    port              = number
    name              = string
    secret_arn        = string
    security_group_id = string
  })
}

variable "domain_name" {
  description = "Hostname the API answers on, e.g. \"api.dev.steelledger.app\"."
  type        = string
}

variable "zone_id" {
  description = "Route 53 zone that holds domain_name."
  type        = string
}

variable "first_image_tag" {
  description = "Commit SHA of an image already in ECR. The service starts on it, and API deploys replace it."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{40}$", var.first_image_tag))
    error_message = "Use the full 40-character commit SHA the image is tagged with."
  }
}

variable "permissions_boundary_arn" {
  description = "IAM boundary for the API's roles. CI can only create them with it."
  type        = string
}
