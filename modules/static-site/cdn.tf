# CloudFront: the only way in to the private bucket (bucket.tf). Visitors hit
# CloudFront over HTTPS, and CloudFront fetches files from S3 on their behalf.

# AWS's own caching rules for static files (long cache, compressed). The web
# deploy's Cache-Control headers can shorten it.
data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

# CloudFront's identity for talking to S3. Every request it sends is signed,
# so the bucket can say "only this distribution may read".
resource "aws_cloudfront_origin_access_control" "web" {
  name                              = "${var.name}-web"
  description                       = "CloudFront signs its requests to ${var.name}-web"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Security headers added to every response.
resource "aws_cloudfront_response_headers_policy" "security" {
  name    = "${var.name}-web-security"
  comment = "Security headers for ${var.name}-web"

  security_headers_config {
    # Browsers only load things from where this says (see variables.tf).
    content_security_policy {
      content_security_policy = var.content_security_policy
      override                = true
    }

    # Stops browsers guessing a file's type (a script disguised as an image).
    content_type_options {
      override = true
    }

    # Stops other sites from putting this one in a frame (clickjacking).
    frame_options {
      frame_option = "DENY"
      override     = true
    }

    # Sends other sites only the origin, not the full URL, when users click out.
    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = true
    }

    # Tells browsers to use HTTPS only, for a year. "preload" marks the site
    # as fit for browsers' built-in HTTPS-only list. The whole .app TLD is
    # already on it, so this changes nothing for visitors, but checkov
    # (CKV_AWS_259) expects it.
    strict_transport_security {
      access_control_max_age_sec = 31536000
      include_subdomains         = true
      preload                    = true
      override                   = true
    }
  }
}

# Redirects any extra hostnames to the main one.
resource "aws_cloudfront_function" "redirect" {
  count = length(var.domain_names) > 1 ? 1 : 0

  # CI can only manage this name prefix (bootstrap/ci-policies.tf).
  name    = "${var.name}-web-redirect"
  comment = "Redirects other hostnames to ${var.domain_names[0]}"
  runtime = "cloudfront-js-2.0"
  code    = templatefile("${path.module}/redirect.js.tftpl", { host = var.domain_names[0] })
}

resource "aws_cloudfront_distribution" "web" {
  #checkov:skip=CKV_AWS_68:No WAF. It costs ~$6/mo plus per-request fees, and this is a public static site with nothing to attack. Revisit if the site takes user input.
  #checkov:skip=CKV2_AWS_47:No WAF, so no Log4j rule either (same reason as CKV_AWS_68).
  #checkov:skip=CKV_AWS_86:No access logs. They need another bucket and nothing reads them yet. Revisit with real users.
  #checkov:skip=CKV_AWS_310:No origin failover. There is one bucket, and a second copy isn't worth the cost for a static site.
  #checkov:skip=CKV_AWS_374:No geo restriction. The site is public worldwide, and nothing limits who may see it.

  enabled             = true
  is_ipv6_enabled     = true
  http_version        = "http2and3"
  comment             = "${var.name} web client"
  aliases             = var.domain_names
  default_root_object = "index.html"
  price_class         = var.price_class

  origin {
    origin_id                = "web-bucket"
    domain_name              = aws_s3_bucket.web.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.web.id
  }

  default_cache_behavior {
    target_origin_id       = "web-bucket"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    cache_policy_id            = data.aws_cloudfront_cache_policy.optimized.id
    response_headers_policy_id = aws_cloudfront_response_headers_policy.security.id

    dynamic "function_association" {
      for_each = aws_cloudfront_function.redirect

      content {
        event_type   = "viewer-request"
        function_arn = function_association.value.arn
      }
    }
  }

  # Single-page app routing: /settings isn't a file, so S3 says "not found".
  # Hand back index.html instead and let the app's router show the page. S3
  # answers 403 (not 404) for a missing file when the caller can't list the
  # bucket, so both are covered.
  custom_error_response {
    error_code            = 403
    response_code         = 200
    response_page_path    = "/index.html"
    error_caching_min_ttl = 10
  }

  custom_error_response {
    error_code            = 404
    response_code         = 200
    response_page_path    = "/index.html"
    error_caching_min_ttl = 10
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.web.certificate_arn # waits for issuance
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
}

# Lets CloudFront read files, and nobody else. The condition pins it to this
# one distribution, so another CloudFront distribution in any account is
# refused even though it signs as the same service.
data "aws_iam_policy_document" "web_bucket" {
  statement {
    sid       = "CloudFrontReadOnly"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.web.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.web.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "web" {
  bucket = aws_s3_bucket.web.id
  policy = data.aws_iam_policy_document.web_bucket.json

  # Two calls on one bucket at once can clash, so wait for the block.
  depends_on = [aws_s3_bucket_public_access_block.web]
}
