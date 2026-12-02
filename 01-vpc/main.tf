# Project 01: a two-AZ VPC. The network itself lives in ../modules/vpc so
# projects 03 and 05 can reuse exactly the same code.
module "vpc" {
  source = "../modules/vpc"

  name                             = "saa-01"
  az_count                         = 2
  enable_nat                       = var.enable_nat
  enable_flow_logs                 = var.enable_flow_logs
  enable_instance_connect_endpoint = true
}

# ---------- a tiny bucket with one file, to prove the S3 endpoint works ----------
resource "aws_s3_bucket" "test" {
  bucket_prefix = "saa-01-endpoint-test-"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "test" {
  bucket                  = aws_s3_bucket.test.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "hello" {
  bucket       = aws_s3_bucket.test.id
  key          = "hello.txt"
  content      = "If you can read this from the private instance, the S3 gateway endpoint works.\n"
  content_type = "text/plain"
}

# ---------- test instance in a private subnet ----------
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# The instance gets S3 read access from a role, never from access keys.
resource "aws_iam_role" "test" {
  count = var.create_test_instance ? 1 : 0
  name  = "saa-01-test-instance"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "test_read_bucket" {
  count = var.create_test_instance ? 1 : 0
  name  = "read-test-bucket"
  role  = aws_iam_role.test[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:GetObject", "s3:ListBucket"]
      Resource = [aws_s3_bucket.test.arn, "${aws_s3_bucket.test.arn}/*"]
    }]
  })
}

resource "aws_iam_instance_profile" "test" {
  count = var.create_test_instance ? 1 : 0
  name  = "saa-01-test-instance"
  role  = aws_iam_role.test[0].name
}

resource "aws_security_group" "test" {
  count       = var.create_test_instance ? 1 : 0
  name        = "saa-01-test-instance"
  description = "Test instance: SSH only from the Instance Connect Endpoint"
  vpc_id      = module.vpc.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "test_ssh" {
  count                        = var.create_test_instance ? 1 : 0
  security_group_id            = aws_security_group.test[0].id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  referenced_security_group_id = module.vpc.eice_security_group_id
}

resource "aws_vpc_security_group_egress_rule" "test_all" {
  count             = var.create_test_instance ? 1 : 0
  security_group_id = aws_security_group.test[0].id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_instance" "test" {
  count                  = var.create_test_instance ? 1 : 0
  ami                    = data.aws_ssm_parameter.al2023.insecure_value
  instance_type          = "t3.micro"
  subnet_id              = module.vpc.private_subnet_ids[0]
  vpc_security_group_ids = [aws_security_group.test[0].id]
  iam_instance_profile   = aws_iam_instance_profile.test[0].name

  credit_specification {
    cpu_credits = "standard"
  }

  metadata_options {
    http_tokens = "required"
  }

  tags = { Name = "saa-01-private-test" }
}
