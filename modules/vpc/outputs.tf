output "vpc_id" {
  value = aws_vpc.this.id
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}

output "azs" {
  value = local.azs
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "private_route_table_id" {
  value = aws_route_table.private.id
}

output "eice_security_group_id" {
  description = "Security group of the Instance Connect Endpoint (null if it is turned off). Allow SSH from this on your instances."
  value       = var.enable_instance_connect_endpoint ? aws_security_group.eice[0].id : null
}

output "flow_logs_bucket" {
  value = var.enable_flow_logs ? aws_s3_bucket.flow_logs[0].bucket : null
}
