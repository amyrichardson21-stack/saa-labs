variable "name" {
  description = "Prefix for every resource name."
  type        = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  description = "Subnets for the load balancer (one per AZ)."
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Subnets for the app servers (one per AZ)."
  type        = list(string)
}

variable "ssh_source_security_group_id" {
  description = "Security group allowed to SSH to the app servers (the Instance Connect Endpoint). Null = no SSH."
  type        = string
  default     = null
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "min_size" {
  type    = number
  default = 2
}

variable "max_size" {
  type    = number
  default = 4
}

variable "desired_capacity" {
  type    = number
  default = 2
}

variable "cpu_target" {
  description = "Target tracking keeps average CPU across the group near this percentage."
  type        = number
  default     = 50
}

variable "instance_profile_name" {
  description = "Optional IAM instance profile for the app servers."
  type        = string
  default     = null
}

variable "db_host" {
  description = "Optional database hostname. If set, the web page shows whether the app can reach it."
  type        = string
  default     = ""
}

variable "app_js" {
  description = "Optional JavaScript served at /app.js and loaded by the web page (project 03's dashboard). Empty = no script."
  type        = string
  default     = ""
}
