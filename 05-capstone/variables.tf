variable "region" {
  description = "AWS Region to build in."
  type        = string
  default     = "us-east-2"
}

variable "alert_email" {
  description = "Where CloudWatch alarms are emailed. Put it in terraform.tfvars, which never goes to GitHub."
  type        = string
}

variable "db_multi_az" {
  description = "Run a standby database in a second AZ with automatic failover. Doubles the database's hourly cost (from credits)."
  type        = bool
  default     = true
}

variable "enable_backup" {
  description = "Create an AWS Backup plan for the database."
  type        = bool
  default     = true
}
