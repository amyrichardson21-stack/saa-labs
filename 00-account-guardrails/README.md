# 00 · Account guardrails

The safety net for every other project. **This one stays deployed** and costs nothing.

| What | Why |
|---|---|
| $5 monthly budget with alerts at 80%, 100% and forecast-100% | You hear about spend before it becomes a bill |
| Account-wide S3 Block Public Access | No bucket in the account can be made public by accident |
| EBS encryption by default | Every new disk is encrypted with the free AWS managed key |
| IAM password policy | Strong passwords for any IAM user |

**Cost:** $0. **Time:** about 20 minutes, after [SETUP.md](../SETUP.md).

## Run it

Follow step 4 in [SETUP.md](../SETUP.md). It imports your existing console budget, then applies the rest.

## Screenshots

![Budget with three alerts](screenshots/00-budget-alerts.png)

![S3 Block Public Access on for the whole account](screenshots/00-s3-block-public-access.png)

![EBS encryption enabled by default in Ohio](screenshots/00-ebs-encryption.png)

## Walkthrough

- **`versions.tf`** pins Terraform and the AWS provider, sets the Region, and uses `default_tags` so every resource is tagged `Project=saa-labs` and `Lab=00-account-guardrails`. Tags are how the leftovers script finds things later.
- **`aws_budgets_budget.monthly`**: a COST budget, MONTHLY, $5. Each `notification` block is one email rule. `ACTUAL` fires on money already spent; `FORECASTED` fires when AWS predicts you'll pass the limit by month end, which is the earlier warning.
- **`aws_s3_account_public_access_block`**: the account-level version of the four bucket switches. It overrides any bucket policy or ACL that tries to go public.
- **`aws_ebs_encryption_by_default`**: a per-Region setting. New volumes and snapshot copies get encrypted with `aws/ebs` unless you pick another key.
- **`aws_iam_account_password_policy`**: applies to IAM users' console passwords. It doesn't affect your root user or passkeys.

**Why import instead of creating?** Terraform only manages what's in its state. `terraform import` adopts the budget you already made, so you don't end up with two.

## Interview questions this answers

- *How do you stop surprise AWS bills?* Budgets with actual and forecasted alerts, plus tearing down hourly resources.
- *How do you make sure nobody exposes an S3 bucket?* Account-level Block Public Access, which beats any bucket-level setting.
- *Budgets vs Cost Explorer?* Budgets alert you ahead of time; Cost Explorer analyzes spend after the fact.

## What I learned

I learned how to import an AWS budget into Terraform. We imported the budget so that Terraform and AWS would be in sync. A plan is written in the Terraform files; it compares my code to the AWS architecture and tells me what it would change. The apply is me actually applying the changes. The S3 block keeping my files private seems to be the most important guardrail for data security.