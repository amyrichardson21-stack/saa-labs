output "site_url" {
  value = "https://${aws_cloudfront_distribution.site.domain_name}"
}

output "direct_s3_url" {
  description = "This should be DENIED. It proves nobody can bypass CloudFront."
  value       = "https://${aws_s3_bucket.site.bucket_regional_domain_name}/index.html"
}

output "distribution_id" {
  value = aws_cloudfront_distribution.site.id
}

output "bucket" {
  value = aws_s3_bucket.site.bucket
}
