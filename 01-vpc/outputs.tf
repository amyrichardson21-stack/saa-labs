output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.vpc.private_subnet_ids
}

output "test_bucket" {
  value = aws_s3_bucket.test.bucket
}

output "test_instance_id" {
  value = var.create_test_instance ? aws_instance.test[0].id : null
}

output "connect_command" {
  description = "Paste this to get a shell on the private test instance."
  value       = var.create_test_instance ? "aws ec2-instance-connect ssh --instance-id ${aws_instance.test[0].id} --connection-type eice" : null
}

output "nat_enabled" {
  value = var.enable_nat
}
