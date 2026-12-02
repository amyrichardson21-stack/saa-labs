data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, var.az_count)
}

# ---------- the VPC ----------
resource "aws_vpc" "this" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${var.name}-vpc" }
}

# ---------- public subnets: 10.0.0.0/24, 10.0.1.0/24 ----------
resource "aws_subnet" "public" {
  count                   = var.az_count
  vpc_id                  = aws_vpc.this.id
  cidr_block              = cidrsubnet(var.cidr, 8, count.index)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false # nothing gets a public IP unless we ask for one
  tags                    = { Name = "${var.name}-public-${local.azs[count.index]}", Tier = "public" }
}

# ---------- private subnets: 10.0.10.0/24, 10.0.11.0/24 ----------
resource "aws_subnet" "private" {
  count             = var.az_count
  vpc_id            = aws_vpc.this.id
  cidr_block        = cidrsubnet(var.cidr, 8, count.index + 10)
  availability_zone = local.azs[count.index]
  tags              = { Name = "${var.name}-private-${local.azs[count.index]}", Tier = "private" }
}

# ---------- internet gateway + public route table ----------
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-igw" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-public-rt" }
}

# This one route is what makes a subnet "public".
resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  count          = var.az_count
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# ---------- private route table (no internet route unless NAT is on) ----------
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-private-rt" }
}

resource "aws_route_table_association" "private" {
  count          = var.az_count
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# ---------- NAT gateway (behind a switch, off by default) ----------
# One NAT in the first AZ keeps the test cheap. For real high availability
# you would run one NAT per AZ, each private subnet routing to its own.
resource "aws_eip" "nat" {
  count  = var.enable_nat ? 1 : 0
  domain = "vpc"
  tags   = { Name = "${var.name}-nat-eip" }
}

resource "aws_nat_gateway" "this" {
  count         = var.enable_nat ? 1 : 0
  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public[0].id
  tags          = { Name = "${var.name}-nat" }
  depends_on    = [aws_internet_gateway.this]
}

resource "aws_route" "private_nat" {
  count                  = var.enable_nat ? 1 : 0
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[0].id
}

# ---------- S3 gateway endpoint (free) ----------
# Lets private subnets reach S3 over the AWS network with no internet path and no NAT charges.
data "aws_region" "current" {}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${data.aws_region.current.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id, aws_route_table.public.id]
  tags              = { Name = "${var.name}-s3-endpoint" }
}

# ---------- EC2 Instance Connect Endpoint (free) ----------
resource "aws_security_group" "eice" {
  count       = var.enable_instance_connect_endpoint ? 1 : 0
  name        = "${var.name}-eice"
  description = "EC2 Instance Connect Endpoint: SSH out to instances in this VPC"
  vpc_id      = aws_vpc.this.id
  tags        = { Name = "${var.name}-eice" }
}

resource "aws_vpc_security_group_egress_rule" "eice_ssh" {
  count             = var.enable_instance_connect_endpoint ? 1 : 0
  security_group_id = aws_security_group.eice[0].id
  description       = "SSH to anything in the VPC"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = var.cidr
}

resource "aws_ec2_instance_connect_endpoint" "this" {
  count              = var.enable_instance_connect_endpoint ? 1 : 0
  subnet_id          = aws_subnet.private[0].id
  security_group_ids = [aws_security_group.eice[0].id]
  tags               = { Name = "${var.name}-eice" }
}

# ---------- VPC Flow Logs to a self-emptying S3 bucket ----------
resource "aws_s3_bucket" "flow_logs" {
  count         = var.enable_flow_logs ? 1 : 0
  bucket_prefix = "${var.name}-flow-logs-"
  force_destroy = true # lets terraform destroy delete it even with logs inside
}

resource "aws_s3_bucket_public_access_block" "flow_logs" {
  count                   = var.enable_flow_logs ? 1 : 0
  bucket                  = aws_s3_bucket.flow_logs[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "flow_logs" {
  count  = var.enable_flow_logs ? 1 : 0
  bucket = aws_s3_bucket.flow_logs[0].id
  rule {
    id     = "expire-after-1-day"
    status = "Enabled"
    filter {}
    expiration {
      days = 1
    }
  }
}

resource "aws_flow_log" "this" {
  count                    = var.enable_flow_logs ? 1 : 0
  vpc_id                   = aws_vpc.this.id
  traffic_type             = "ALL"
  log_destination_type     = "s3"
  log_destination          = aws_s3_bucket.flow_logs[0].arn
  max_aggregation_interval = 60
  tags                     = { Name = "${var.name}-flow-logs" }
}
