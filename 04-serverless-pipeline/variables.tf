variable "region" {
  description = "AWS Region to build in."
  type        = string
  default     = "us-east-2"
}

variable "break_lambda" {
  description = "Set to true to make the Lambda fail on purpose, so you can watch messages land in the dead-letter queue."
  type        = bool
  default     = false
}
