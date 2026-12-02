variable "region" {
  description = "AWS Region to build in."
  type        = string
  default     = "us-east-2"
}

variable "alert_email" {
  description = "Where budget alerts are sent. Put it in terraform.tfvars, which never goes to GitHub."
  type        = string
}

variable "budget_name" {
  description = "Name of the monthly budget. Match your existing console budget's name if you import it."
  type        = string
  default     = "monthly-5-usd"
}

variable "monthly_limit_usd" {
  type    = number
  default = 5
}
