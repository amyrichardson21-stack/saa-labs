# saa-labs

Hands-on AWS projects I built while studying for the **AWS Certified Solutions Architect – Associate (SAA-C03)** exam. Everything is infrastructure as code in **Terraform**, so each project can be built, tested and torn down with one command.

| # | Project | What it shows | Exam domains |
|---|---|---|---|
| 00 | [Account guardrails](00-account-guardrails/) | Budget alerts, account-wide S3 public access block, default EBS encryption, IAM password policy | Secure, Cost |
| 01 | [Two-AZ VPC](01-vpc/) | Public/private subnets in 2 AZs, routing, S3 gateway endpoint, NAT on a switch, Flow Logs, bastion-free SSH | Secure, Resilient |
| 02 | [Static site on S3 + CloudFront](02-static-site/) | Private bucket, Origin Access Control, HTTPS only, edge caching | Secure, Performance |
| 03 | [Auto Scaling web tier](03-web-tier/) | ALB across 2 AZs, Auto Scaling with target tracking, self-healing, layered security groups, and a live JavaScript dashboard I wrote | Resilient, Performance |
| 04 | [Serverless upload pipeline](04-serverless-pipeline/) | S3 events → SQS with a dead-letter queue → Lambda → DynamoDB, least-privilege IAM | Resilient, Cost |
| 05 | [Three-tier capstone](05-capstone/) | ALB → Auto Scaling app → RDS MySQL Multi-AZ, Parameter Store, CloudWatch alarms, AWS Backup | All four |

Projects 01, 03 and 05 build on each other. The network lives in [`modules/vpc`](modules/vpc/) and the web tier in [`modules/web_tier`](modules/web_tier/), and later projects reuse both instead of copying code.

## How I keep it at $0

- Each project is built, tested, screenshotted and **destroyed in one sitting**. Only project 00 stays deployed.
- Anything that bills by the hour is either off by default (the NAT gateway) or only exists during the sitting (load balancers, the database).
- Free choices wherever they still meet the requirement: AWS managed encryption keys, Parameter Store instead of Secrets Manager, an S3 gateway endpoint instead of NAT, an EC2 Instance Connect Endpoint instead of a bastion host, logs that expire after a day.
- Every bucket has `force_destroy`, so `terraform destroy` never gets stuck on files.
- [`scripts/check-leftovers.sh`](scripts/check-leftovers.sh) lists anything that could still be using credits after a destroy.

## Running a project

See [SETUP.md](SETUP.md) once, then in any project folder:

```bash
terraform init      # first time only
terraform apply     # build it
# ...test, take screenshots...
terraform destroy   # tear it all down
../scripts/check-leftovers.sh
```

A GitHub Action checks formatting and validates every project on each push. It has no AWS access.
