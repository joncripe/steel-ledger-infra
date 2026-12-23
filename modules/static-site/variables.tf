variable "name" {
  description = "Name prefix, e.g. \"steel-ledger-dev\". The bucket is \"<name>-web\", and the CI role (bootstrap/ci-policies.tf, WebBucket) can only create a bucket with exactly that name."
  type        = string
}

variable "domain_names" {
  description = "Hostnames the site answers to, e.g. [\"dev.steelledger.app\"]. The first is the main one; any others redirect to it."
  type        = list(string)

  validation {
    condition     = length(var.domain_names) >= 1
    error_message = "List at least one hostname."
  }
}

variable "zone_id" {
  description = "Route 53 zone that holds domain_names."
  type        = string
}

variable "content_security_policy" {
  description = "Content-Security-Policy header for every response. The default only allows files from the site's own host, bans framing, plugins and a changed base URL, so loosen it (API host, fonts) only when the web app needs it."
  type        = string
  default     = "default-src 'self'; frame-ancestors 'none'; base-uri 'self'; object-src 'none'"
}

variable "price_class" {
  description = "Which CloudFront edge locations serve the site. PriceClass_100 (North America + Europe) is the cheapest."
  type        = string
  default     = "PriceClass_100"

  validation {
    condition     = contains(["PriceClass_100", "PriceClass_200", "PriceClass_All"], var.price_class)
    error_message = "Use PriceClass_100, PriceClass_200 or PriceClass_All."
  }
}
