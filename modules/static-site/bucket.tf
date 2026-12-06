# The private bucket that holds the built web app (index.html + assets).
#
# Nothing public can read it: the only reader is CloudFront, through the
# bucket policy in cdn.tf. CI never uploads here (TSL-46 adds that, with its
# own role).

resource "aws_s3_bucket" "web" {
  #checkov:skip=CKV_AWS_145:SSE-S3 (AES256) is enough for public site files. A KMS key would add ~$1/mo and a key policy for CloudFront to read through, and protects nothing secret.
  #checkov:skip=CKV_AWS_144:No cross-region replication. The files are rebuilt from the web repo in minutes, so a second copy in another region isn't worth the cost.
  #checkov:skip=CKV_AWS_18:No S3 access logging. CloudFront is the only reader, and nothing would read these logs yet. Revisit with real users.
  #checkov:skip=CKV2_AWS_62:No event notifications. Nothing reacts to uploads.

  # Must stay "<name>-web": the CI role is only allowed to create this name
  # (bootstrap/ci-policies.tf, WebBucket).
  bucket = "${var.name}-web"
}

# Belt and braces: even a mistaken bucket policy or ACL can't make it public.
resource "aws_s3_bucket_public_access_block" "web" {
  bucket = aws_s3_bucket.web.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Turns ACLs off: the bucket owner owns every object, and only policies
# decide access.
resource "aws_s3_bucket_ownership_controls" "web" {
  bucket = aws_s3_bucket.web.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Keeps old copies of each file, so a bad upload can be rolled back.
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

# Versioning keeps every old upload forever unless told otherwise.
resource "aws_s3_bucket_lifecycle_configuration" "web" {
  bucket = aws_s3_bucket.web.id

  # The old-version rule only means something once versioning is on, so
  # create it first.
  depends_on = [aws_s3_bucket_versioning.web]

  rule {
    id     = "expire-old-versions"
    status = "Enabled"

    filter {}

    # Replaced or deleted files stay recoverable for 30 days, then go.
    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    # Uploads that never finished (a cancelled `aws s3 sync`) are billed
    # until cleaned up.
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}
