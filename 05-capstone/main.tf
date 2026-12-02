# Project 05 (capstone): three tiers across two AZs.
#   Internet -> ALB (public subnets) -> Auto Scaling app (private) -> RDS MySQL Multi-AZ (private)
# Plus: password in Parameter Store, CloudWatch alarms to email, AWS Backup.

locals {
  name = "saa-05"
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ---------- network (project 01's module) ----------
module "vpc" {
  source = "../modules/vpc"

  name                             = local.name
  az_count                         = 2
  enable_nat                       = false
  enable_flow_logs                 = false
  enable_instance_connect_endpoint = true
}

# ---------- database password, generated and stored in Parameter Store ----------
# Parameter Store standard parameters are free. Secrets Manager would add
# automatic rotation, but costs $0.40 per secret per month.
resource "random_password" "db" {
  length           = 24
  special          = true
  override_special = "!#%^*()-_=+" # characters RDS accepts
}

resource "aws_ssm_parameter" "db_password" {
  name        = "/saa-labs/${local.name}/db-password"
  description = "Master password for the capstone database"
  type        = "SecureString" # encrypted with the free AWS managed key aws/ssm
  value       = random_password.db.result
}

# ---------- app tier (project 03's module) ----------
resource "aws_iam_role" "app" {
  name = "${local.name}-app"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# The app may read its own database password and nothing else.
resource "aws_iam_role_policy" "app_read_password" {
  name = "read-db-password"
  role = aws_iam_role.app.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "ssm:GetParameter"
      Resource = aws_ssm_parameter.db_password.arn
    }]
  })
}

resource "aws_iam_instance_profile" "app" {
  name = "${local.name}-app"
  role = aws_iam_role.app.name
}

module "web" {
  source = "../modules/web_tier"

  name                         = local.name
  vpc_id                       = module.vpc.vpc_id
  public_subnet_ids            = module.vpc.public_subnet_ids
  private_subnet_ids           = module.vpc.private_subnet_ids
  ssh_source_security_group_id = module.vpc.eice_security_group_id
  instance_profile_name        = aws_iam_instance_profile.app.name
  db_host                      = aws_db_instance.this.address

  min_size         = 2
  desired_capacity = 2
  max_size         = 4
}

# ---------- database tier ----------
resource "aws_db_subnet_group" "this" {
  name       = "${local.name}-db"
  subnet_ids = module.vpc.private_subnet_ids
}

resource "aws_security_group" "db" {
  name        = "${local.name}-db"
  description = "Database: MySQL only from the app servers"
  vpc_id      = module.vpc.vpc_id
  tags        = { Name = "${local.name}-db" }
}

resource "aws_vpc_security_group_ingress_rule" "db_from_app" {
  security_group_id            = aws_security_group.db.id
  description                  = "MySQL from the app tier"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = module.web.app_security_group_id
}

resource "aws_db_instance" "this" {
  identifier     = "${local.name}-db"
  engine         = "mysql"
  engine_version = "8.4"
  # Never let RDS move this database onto paid Extended Support.
  engine_lifecycle_support = "open-source-rds-extended-support-disabled"

  instance_class    = "db.t4g.micro"
  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true # free AWS managed key aws/rds

  db_name  = "app"
  username = "admin"
  password = random_password.db.result

  multi_az               = var.db_multi_az
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false

  backup_retention_period  = 1
  delete_automated_backups = true
  skip_final_snapshot      = true # no leftover snapshot after destroy
  deletion_protection      = false
  apply_immediately        = true
}

# ---------- alarms -> SNS -> your email ----------
resource "aws_sns_topic" "alarms" {
  name = "${local.name}-alarms"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = var.alert_email # AWS emails you a link to confirm first
}

resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${local.name}-alb-5xx"
  alarm_description   = "The load balancer returned 5xx errors (no healthy servers, or the app is failing)."
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_ELB_5XX_Count"
  dimensions          = { LoadBalancer = module.web.alb_arn_suffix }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alarms.arn]
}

resource "aws_cloudwatch_metric_alarm" "app_cpu" {
  alarm_name          = "${local.name}-app-cpu-high"
  alarm_description   = "Average CPU across the app servers is above 70%."
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { AutoScalingGroupName = module.web.asg_name }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = 70
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alarms.arn]
}

# ---------- AWS Backup for the database ----------
resource "aws_backup_vault" "this" {
  count         = var.enable_backup ? 1 : 0
  name          = "${local.name}-vault"
  force_destroy = true # delete recovery points with the vault, so destroy never gets stuck
}

resource "aws_backup_plan" "this" {
  count = var.enable_backup ? 1 : 0
  name  = "${local.name}-daily"
  rule {
    rule_name         = "daily"
    target_vault_name = aws_backup_vault.this[0].name
    schedule          = "cron(0 5 * * ? *)" # 05:00 UTC daily
    lifecycle {
      delete_after = 1 # keep each backup for 1 day
    }
  }
}

resource "aws_iam_role" "backup" {
  count = var.enable_backup ? 1 : 0
  name  = "${local.name}-backup"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "backup" {
  count      = var.enable_backup ? 1 : 0
  role       = aws_iam_role.backup[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_backup_selection" "db" {
  count        = var.enable_backup ? 1 : 0
  name         = "${local.name}-db"
  plan_id      = aws_backup_plan.this[0].id
  iam_role_arn = aws_iam_role.backup[0].arn
  resources    = [aws_db_instance.this.arn]
}
