# One-time setup (about 45 minutes)

You do this once, on your Mac. After this, every project is just `terraform apply` and `terraform destroy`.

## 1. Install the tools

Install [Homebrew](https://brew.sh) if you don't have it, then:

```bash
brew install awscli
brew tap hashicorp/tap && brew install hashicorp/tap/terraform
brew install git
aws --version        # needs 2.32 or newer for "aws login"
terraform -version
```

## 2. Log the CLI in, with no access keys

Use your everyday admin user (`amy-admin`), not root. `aws login` opens your browser, you sign in with your passkey like normal, and the CLI gets short-lived credentials. No access keys are ever saved on your Mac.

```bash
aws login --profile saa
# when it asks for a Region, enter: us-east-2
aws sts get-caller-identity --profile saa   # should show .../amy-admin
```

Then tell every terminal window to use that profile:

```bash
echo 'export AWS_PROFILE=saa' >> ~/.zshrc && source ~/.zshrc
```

The login lasts for a working session, not forever. When commands start failing with an expired-token error, run `aws login --profile saa` again.

> If Terraform ever says it can't find credentials even though `aws sts get-caller-identity` works, run this in the same terminal and try again:
> `eval "$(aws configure export-credentials --profile saa --format env)"`

## 3. Create the GitHub repo

1. On GitHub, create a **public** repo called `saa-labs`, with no README (this kit has one).
2. Make your commits use GitHub's private email so your real address isn't public: GitHub → Settings → Emails → turn on **Keep my email addresses private**, then copy the `...@users.noreply.github.com` address shown there.
3. In the `saa-labs` folder of this kit:

```bash
git init
git config user.name "Your Name"
git config user.email "12345678+yourname@users.noreply.github.com"
git add .
git commit -m "Starter kit"
git branch -M main
git remote add origin https://github.com/YOUR-USERNAME/saa-labs.git
git push -u origin main
```

4. Open the repo's **Actions** tab. The `terraform-checks` run should go green within a couple of minutes.

## 4. Project 00: put your budget under Terraform

You already made a $5 budget in the console in Week 1. Bring that same budget under Terraform instead of making a second one:

```bash
cd 00-account-guardrails
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars: your email, and budget_name = the exact name of your console budget
terraform init
terraform import aws_budgets_budget.monthly "$(aws sts get-caller-identity --query Account --output text):YOUR BUDGET NAME"
terraform apply
```

`terraform apply` then adds the other guardrails (S3 public access block, default EBS encryption, password policy) and updates the budget's alerts. Read the plan before typing `yes`: it should **create 3** and **change 1** (the budget), and destroy nothing.

## Rules before every push

- Never commit `terraform.tfvars`, `*.tfstate` or anything with keys. The `.gitignore` already blocks them; `git status` before `git add` is a good habit anyway.
- Crop your account ID and email out of every screenshot.
