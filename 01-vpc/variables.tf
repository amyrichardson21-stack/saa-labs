variable "region" {
  description = "AWS Region to build in."
  type        = string
  default     = "us-east-2"
}

variable "enable_nat" {
  description = "Turn on the NAT gateway for the internet test, then turn it off again. Bills by the hour."
  type        = bool
  default     = false
}

variable "enable_flow_logs" {
  type    = bool
  default = true
}

variable "create_test_instance" {
  description = "A t3.micro in a private subnet for testing the S3 endpoint and NAT."
  type        = bool
  default     = true
}
