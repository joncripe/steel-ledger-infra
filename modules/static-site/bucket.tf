# See docs/adr/0011-dns-and-static-web-hosting.md

resource "aws_s3_bucket" "web" {
  #checkov:skip=CKV_AWS_145:SSE-S3 (AES256) is enough for public site files. A KMS key would add ~$1/mo and a key policy for CloudFront to read through, and protects nothing secret.
  #checkov:skip=CKV_AWS_144:No cross-region replication. The files are rebuilt from the web repo in minutes, so a second copy in another region isn't worth the cost.
  #checkov:skip=CKV_AWS_18:No S3 access logging. CloudFront is the only reader, and nothing would read these logs yet. Revisit with real users.
  #checkov:skip=CKV2_AWS_62:No event notifications. Nothing reacts to uploads.

  bucket = "${var.name}-web"
}

resource "aws_s3_bucket_public_access_block" "web" {
  bucket = aws_s3_bucket.web.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "web" {
  bucket = aws_s3_bucket.web.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "web" {
  bucket = aws_s3_bucket.web.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "web" {
  bucket = aws_s3_bucket.web.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "web" {
  bucket = aws_s3_bucket.web.id

  depends_on = [aws_s3_bucket_versioning.web]

  rule {
    id     = "expire-old-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}
