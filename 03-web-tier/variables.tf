variable "region" {
  description = "AWS Region to build in."
  type        = string
  default     = "us-east-2"
}

variable "max_size" {
  description = "Most servers Auto Scaling may run during the stress test."
  type        = number
  default     = 4
}
