# Project 03: an Auto Scaling web tier behind an Application Load Balancer.
# It reuses project 01's network code and adds the web tier module on top.

module "vpc" {
  source = "../modules/vpc"

  name                             = "saa-03"
  az_count                         = 2
  enable_nat                       = false # the app needs no internet, so no NAT charges
  enable_flow_logs                 = false
  enable_instance_connect_endpoint = true # for SSH during the stress test
}

module "web" {
  source = "../modules/web_tier"

  name                         = "saa-03"
  vpc_id                       = module.vpc.vpc_id
  public_subnet_ids            = module.vpc.public_subnet_ids  # load balancer
  private_subnet_ids           = module.vpc.private_subnet_ids # app servers
  ssh_source_security_group_id = module.vpc.eice_security_group_id

  min_size         = 2
  desired_capacity = 2
  max_size         = var.max_size
  cpu_target       = 50

  # My own JavaScript dashboard, served by every app server.
  app_js = file("${path.module}/dashboard/app.js")
}
