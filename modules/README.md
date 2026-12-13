# Modules

Reusable building blocks, so later projects build on earlier ones instead of copying them.

- **`vpc/`**: two-AZ VPC with public and private subnets, an S3 gateway endpoint, an optional NAT gateway, optional Flow Logs and an EC2 Instance Connect Endpoint. Used by projects 01, 03 and 05.
- **`web_tier/`**: Application Load Balancer, launch template and Auto Scaling group with CPU target tracking, plus the security groups between them. Each server answers `/whoami` and can serve an optional JavaScript file (`app_js`), which project 03 uses for its dashboard. Used by projects 03 and 05.

Each module has `variables.tf` (its inputs), `main.tf` (its resources) and `outputs.tf` (what it hands back to the project that calls it).
