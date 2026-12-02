variable "region" {
  description = "AWS Region for the bucket. CloudFront itself is global."
  type        = string
  default     = "us-east-2"
}

variable "use_customer_managed_key" {
  description = "Encrypt with your own KMS key instead of SSE-S3. Costs about $1/month (prorated) and the key takes at least 7 days to delete, so it is off by default."
  type        = bool
  default     = false
}
