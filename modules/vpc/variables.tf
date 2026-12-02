variable "name" {
  description = "Prefix for every resource name, e.g. \"saa-01\"."
  type        = string
}

variable "cidr" {
  description = "The VPC's IP range."
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "How many Availability Zones to spread the subnets across."
  type        = number
  default     = 2
}

variable "enable_nat" {
  description = "Create a NAT gateway so private subnets can reach the internet. Bills by the hour, so it is off unless you are testing it."
  type        = bool
  default     = false
}

variable "enable_flow_logs" {
  description = "Record VPC Flow Logs to a small S3 bucket that empties itself after a day."
  type        = bool
  default     = false
}

variable "enable_instance_connect_endpoint" {
  description = "Create an EC2 Instance Connect Endpoint (free) so you can SSH to private instances with no bastion and no public IP."
  type        = bool
  default     = true
}
