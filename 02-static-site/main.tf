# Project 02: a private S3 bucket served worldwide over HTTPS by CloudFront.

data "aws_caller_identity" "current" {}

resource "random_id" "suffix" {
  byte_length = 3
}

# ---------- the private bucket ----------
resource "aws_s3_bucket" "site" {
  bucket        = "saa-02-site-${random_id.suffix.hex}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "site" {
  bucket                  = aws_s3_bucket.site.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "site" {
  bucket = aws_s3_bucket.site.id
  rule {
    object_ownership = "BucketOwnerEnforced" # ACLs off, the bucket owner owns everything
  }
}

# Encryption at rest. SSE-S3 is free. The AWS managed key aws/s3 can't be used
# here, because CloudFront can only decrypt KMS objects when the key policy
# lets it, and you can't edit an AWS managed key's policy.
resource "aws_kms_key" "site" {
  count                   = var.use_customer_managed_key ? 1 : 0
  description             = "saa-02 static site bucket"
  deletion_window_in_days = 7
  enable_key_rotation     = true
}

resource "aws_kms_key_policy" "site" {
  count  = var.use_customer_managed_key ? 1 : 0
  key_id = aws_kms_key.site[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AccountAdmins"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "CloudFrontCanDecrypt"
        Effect    = "Allow"
        Principal = { Service = "cloudfront.amazonaws.com" }
        Action    = "kms:Decrypt"
        Resource  = "*"
        Condition = { StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.site.arn } }
      }
    ]
  })
}

resource "aws_s3_bucket_server_side_encryption_configuration" "site" {
  bucket = aws_s3_bucket.site.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.use_customer_managed_key ? "aws:kms" : "AES256"
      kms_master_key_id = var.use_customer_managed_key ? aws_kms_key.site[0].arn : null
    }
    bucket_key_enabled = var.use_customer_managed_key
  }
}

# ---------- upload everything in ./site ----------
locals {
  mime = {
    html = "text/html", css = "text/css", js = "application/javascript", json = "application/json",
    png  = "image/png", jpg = "image/jpeg", jpeg = "image/jpeg", gif = "image/gif", svg = "image/svg+xml",
    webp = "image/webp", ico = "image/x-icon", txt = "text/plain", woff = "font/woff", woff2 = "font/woff2"
  }
  files = fileset("${path.module}/site", "**")
}

resource "aws_s3_object" "site" {
  for_each     = local.files
  bucket       = aws_s3_bucket.site.id
  key          = each.value
  source       = "${path.module}/site/${each.value}"
  etag         = filemd5("${path.module}/site/${each.value}")
  content_type = lookup(local.mime, lower(reverse(split(".", each.value))[0]), "application/octet-stream")
  depends_on   = [aws_s3_bucket_server_side_encryption_configuration.site]
}

# ---------- CloudFront ----------
resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "saa-02-site-${random_id.suffix.hex}"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "site" {
  enabled             = true
  comment             = "saa-labs project 02"
  default_root_object = "index.html"
  price_class         = "PriceClass_100" # North America + Europe edges only: the cheapest class

  origin {
    origin_id                = "s3-site"
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }

  default_cache_behavior {
    target_origin_id       = "s3-site"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    cache_policy_id        = "658327ea-f89d-4fab-a63d-7e88639e58f6" # AWS managed policy "CachingOptimized"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true # free HTTPS on the *.cloudfront.net name
  }
}

# ---------- bucket policy: only this distribution may read, HTTPS only ----------
resource "aws_s3_bucket_policy" "site" {
  bucket = aws_s3_bucket.site.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudFrontRead"
        Effect    = "Allow"
        Principal = { Service = "cloudfront.amazonaws.com" }
        Action    = "s3:GetObject"
        Resource  = "${aws_s3_bucket.site.arn}/*"
        Condition = { StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.site.arn } }
      },
      {
        Sid       = "DenyPlainHTTP"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [aws_s3_bucket.site.arn, "${aws_s3_bucket.site.arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }
    ]
  })
  depends_on = [aws_s3_bucket_public_access_block.site]
}
