# 05 · Three-tier capstone

Everything together: the network from project 01, the web tier from project 03, plus a Multi-AZ MySQL database, a generated password in Parameter Store, email alarms and backups. Each web page shows which AZ answered and whether that server can reach the database.

```mermaid
flowchart TB
  user([Visitor]) -- HTTP --> alb
  subgraph VPC["VPC (modules/vpc)"]
    alb["Application Load Balancer<br/>public subnets"]
    subgraph app["Auto Scaling app tier (modules/web_tier), private subnets"]
      a["App AZ a"]
      b["App AZ b"]
    end
    subgraph db["Database tier, private subnets"]
      p[("RDS MySQL primary<br/>AZ a")]
      s[("Standby<br/>AZ b")]
    end
  end
  alb --> a & b
  a & b -- "3306, app SG only" --> p
  p -. "synchronous replication" .-> s
  ps["Parameter Store<br/>db password"] -.-> p
  cw["CloudWatch alarms"] --> sns["SNS"] --> mail([Your email])
  bk["AWS Backup plan"] -.-> p
```

**Cost:** roughly $0.10–0.15 an hour of credits while it's up (Multi-AZ database, load balancer, two servers). Set `db_multi_az = false` to halve the database part. **Time:** about 4 hours across two sittings: write and read through it in Week 10, then deploy, test and destroy in one sitting in Week 11.

## Run it (one sitting)

```bash
cd 05-capstone
cp terraform.tfvars.example terraform.tfvars   # add your email
terraform init
terraform apply          # 15–25 minutes: Multi-AZ RDS is the slow part
```

Then:

1. **Confirm the email** AWS sent to "AWS Notification – Subscription Confirmation".
2. **Open the site:** `terraform output url`. The page shows the AZ, and "Database ...: reachable on port 3306".
3. **Fail over the database:** `eval "$(terraform output -raw failover_command)"`. In the RDS console, watch the primary move to the other AZ (1–2 minutes). Refresh the site.
4. **Trigger an alarm:** `eval "$(terraform output -raw test_alarm_command)"`. The alarm email arrives in a minute or two.
5. **Back up now:** `eval "$(terraform output -raw backup_now_command)"`, then watch AWS Backup → Jobs.
6. Take the screenshots, then:

```bash
terraform destroy        # about 10–15 minutes
../scripts/check-leftovers.sh
```

## Screenshots to take

1. The site showing "reachable" from both AZs.
2. RDS → the database's Configuration tab before and after failover (the primary AZ changes).
3. The alarm email (crop your address).
4. The completed backup job.
5. Parameter Store showing the parameter as a SecureString (the value stays hidden).

## Walkthrough

**Reuse:** `module "vpc"` and `module "web"` are the same code as projects 01 and 03. The capstone only adds what's new, so it stays short.

**Password, no human ever sees it:**
- `random_password` generates 24 characters, limited to symbols RDS accepts.
- `aws_ssm_parameter` stores it as a **SecureString**, encrypted with the free AWS managed key `aws/ssm`. Parameter Store standard parameters are free. Secrets Manager would add automatic rotation but costs $0.40 per secret per month. On the exam, "rotate automatically" points to Secrets Manager.
- The app servers' IAM role may read **only this one parameter**. (The demo app only checks the connection, so it never fetches the password. A real app would read it at startup.)
- The password also sits in Terraform's state file. That's one reason state never goes to GitHub.

**Database (`aws_db_instance`):**
- MySQL **8.4** on `db.t4g.micro` with 20 GB gp3, encrypted with the free `aws/rds` key.
- `engine_lifecycle_support = "open-source-rds-extended-support-disabled"` makes sure AWS never moves it onto paid Extended Support.
- `multi_az = true` keeps a **synchronous standby in the other AZ** with automatic failover. It is not a read replica: you can't read from it.
- It sits in the private subnets (`aws_db_subnet_group`), isn't publicly accessible, and its security group allows 3306 **only from the app servers' security group**.
- `skip_final_snapshot` and `delete_automated_backups` mean nothing is left behind after `destroy`.

**Alarms:** an SNS topic with your email subscribed. One alarm fires on any load balancer 5xx error in a minute, and the other on average app CPU above 70% for 10 minutes. `treat_missing_data = "notBreaching"` stops the 5xx alarm firing just because there's no traffic.

**Backups:** an AWS Backup vault, a daily plan that keeps each backup for one day, a selection pointing at the database, and the role AWS Backup uses. `force_destroy` on the vault deletes its recovery points too, so `terraform destroy` doesn't get stuck.

## Design decisions by exam domain

| Domain | Decision |
|---|---|
| Secure | Private subnets for app and database, security-group chaining, SecureString password, IMDSv2, encryption at rest everywhere |
| Resilient | Two AZs at every tier, ELB health checks with self-healing Auto Scaling, Multi-AZ RDS with automatic failover, AWS Backup |
| High-performing | Load balancing across AZs, target tracking that adds servers under load |
| Cost-optimized | No NAT (S3 gateway endpoint instead), Parameter Store over Secrets Manager, Graviton `db.t4g.micro`, gp3, 1-day retention, torn down after every test |

## Interview questions this answers

- *Multi-AZ vs read replica?* Multi-AZ is synchronous and gives automatic failover for availability. Read replicas are asynchronous and scale reads.
- *How do you give an app its database password without hard-coding it?* Store it in Parameter Store or Secrets Manager and let the instance role read only that entry.
- *Your RDS must fail over automatically if an AZ goes down. What do you turn on?* Multi-AZ.
- *How do you get paged when the app breaks?* CloudWatch alarms → SNS → email or chat.

## What I learned

_Write 3–5 sentences in your own words here._
