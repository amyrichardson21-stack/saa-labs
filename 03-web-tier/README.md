# 03 · Auto Scaling web tier

A web app that survives losing a server or a whole Availability Zone, and adds servers when it's busy. It reuses project 01's network module and adds a reusable web tier module on top. The page also runs a live dashboard I wrote myself in JavaScript, which shows the load balancer spreading requests across servers in real time.

```mermaid
flowchart TB
  user([Visitor]) -- HTTP --> alb
  subgraph VPC["VPC (modules/vpc)"]
    alb["Application Load Balancer<br/>public subnets, both AZs"]
    subgraph ASG["Auto Scaling group: min 2, max 4, target 50% CPU"]
      a["App server<br/>private subnet AZ a"]
      b["App server<br/>private subnet AZ b"]
    end
    eice[Instance Connect Endpoint]
  end
  alb --> a & b
  you([You]) -- SSH for the stress test --> eice --> a
```

**Cost:** about $0.05 an hour of credits while it's up (the load balancer plus two or more t3.micro servers). **Time:** about 2 hours. Destroy it the same day.

## My JavaScript dashboard

[`dashboard/app.js`](dashboard/app.js) is my own code, written while learning JavaScript. Once a second it asks the servers `/whoami`, counts which server and AZ answered, and shows the totals on the page. When a server is terminated it stops answering, so it drops off the dashboard and its replacement appears.

I wrote and tested it on my Mac first, with no AWS running, using a practice server that pretends to be the load balancer:

```bash
cd 03-web-tier/dashboard
python3 practice-server.py      # then open http://localhost:8000, Control + C to stop
```

The practice server takes turns between two pretend servers and "replaces" one every 45 seconds, like Auto Scaling does. Terraform copies `app.js` onto every real server at boot.

## Run it (one sitting)

```bash
cd 03-web-tier
terraform init
terraform apply                 # about 4 minutes
terraform output url            # open it: the dashboard counts answers from both AZs
```

Give the servers 2–3 minutes to boot and pass health checks before you open it.

**Self-healing:** terminate one server in the EC2 console. Within a few minutes the load balancer marks it unhealthy and Auto Scaling launches a replacement.

**Scale-out:** get a shell on a server and max out its CPU:

```bash
eval "$(terraform output -raw list_instances_command)"    # pick an instance ID
aws ec2-instance-connect ssh --instance-id i-XXXX --connection-type eice
for i in 1 2; do yes > /dev/null & done             # both vCPUs to 100%
```

Watch EC2 → Auto Scaling groups → `saa-03-asg` → Activity. Target tracking needs a few minutes of high CPU before it adds servers, so give it 5–15 minutes. Then stop the load with `killall yes` and exit.

```bash
terraform destroy
../scripts/check-leftovers.sh
```

## Screenshots to take

1. The page in two refreshes showing different AZs.
2. Target group → Targets: all healthy across both AZs.
3. Auto Scaling activity history showing the replacement after you terminated one.
4. Activity history showing the scale-out during the stress test.
5. My dashboard during the self-healing test: the terminated server marked gone and its replacement counting up.

## Walkthrough

**`main.tf`** is just two module calls: the network from project 01 (with NAT off, since the servers never need the internet) and the web tier, which also gets my dashboard script with `app_js = file("dashboard/app.js")`.

**`modules/web_tier/main.tf`**:
- **Security groups in a chain:** the ALB's group allows HTTP from anywhere, the app's group allows HTTP **only from the ALB's group**, and SSH only from the Instance Connect Endpoint's group. Referencing security groups instead of IP ranges keeps it correct even as servers come and go.
- **`aws_lb` + `aws_lb_target_group` + `aws_lb_listener`**: an internet-facing Application Load Balancer in the public subnets of both AZs. It forwards port 80 to the target group, which health-checks `/health` every 15 seconds. `deregistration_delay = 10` makes scale-in and destroy faster.
- **`aws_launch_template`**: the recipe for each server. It uses the latest Amazon Linux 2023 image (looked up from a public SSM parameter), IMDSv2 only, `standard` CPU credits so the stress test can't create surprise charges, and user data from `app.sh.tftpl`.
- **`app.sh.tftpl`**: runs at boot. It reads the instance ID and AZ from instance metadata and starts a small Python web server under systemd. Besides the page, it answers `/health` for the load balancer, `/whoami` with a tiny JSON message for the dashboard, and `/app.js` with my dashboard script, which Terraform passes in from `03-web-tier/dashboard/app.js` (base64 encoded so any character survives). Python comes with Amazon Linux, so the servers need no internet access at all.
- **`aws_autoscaling_group`**: spreads servers across the private subnets, registers them with the target group, and uses `health_check_type = "ELB"` so a server the load balancer considers unhealthy is replaced, not just one that has crashed. `instance_refresh` rolls out a changed launch template automatically.
- **`aws_autoscaling_policy`**: target tracking keeps average CPU near 50%, adding or removing servers on its own.

## Interview questions this answers

- *Minimum change to make a single-AZ web tier highly available?* Multiple AZs behind a load balancer, with an Auto Scaling group.
- *ALB vs NLB?* ALB is layer 7 (HTTP, paths, hosts). NLB is layer 4 (TCP/UDP, static IPs, extreme throughput).
- *EC2 vs ELB health checks in an ASG?* EC2 checks only catch a dead instance. ELB checks also catch an app that's running but not responding.
- *Traffic spikes every Monday at 9 AM. Which scaling?* Scheduled or predictive scaling, so capacity is there before the spike.
- *Why does each request reach a different server, and how would you keep a user on one?* The ALB spreads requests across healthy targets (round robin by default). Sticky sessions use a cookie to keep a user on the same target.
- *Why put app servers in private subnets?* They're only reachable through the load balancer, which shrinks the attack surface.

## What I learned

_Write 3–5 sentences in your own words here._
