# 01 · Two-AZ VPC

A production-style network: public and private subnets in two Availability Zones, built from a reusable module that projects 03 and 05 also use.

```mermaid
flowchart TB
  internet((Internet)) --- igw[Internet gateway]
  subgraph VPC["VPC 10.0.0.0/16"]
    subgraph AZa["AZ a"]
      pubA["Public 10.0.0.0/24"]
      privA["Private 10.0.10.0/24<br/>test instance"]
    end
    subgraph AZb["AZ b"]
      pubB["Public 10.0.1.0/24"]
      privB["Private 10.0.11.0/24"]
    end
    eice[EC2 Instance Connect Endpoint]
    s3ep[S3 gateway endpoint]
    nat["NAT gateway<br/>(off by default)"]
  end
  igw --- pubA & pubB
  privA -. "route table" .-> s3ep --> s3[(S3 bucket)]
  privA -. "only if enable_nat" .-> nat --> igw
  you([You]) -- "aws ec2-instance-connect ssh" --> eice --> privA
```

**Cost:** pennies of credits per sitting (one t3.micro). The NAT gateway adds about $0.05 an hour of credits **only while it's switched on**. **Time:** about 1.5 hours.

## Run it (one sitting)

```bash
cd 01-vpc
terraform init
terraform apply                      # about 3 minutes
terraform output test_bucket         # note the bucket name
eval "$(terraform output -raw connect_command)"   # SSH to the private instance
```

On the private instance (put your bucket name in):

```bash
aws s3 cp s3://YOUR-TEST-BUCKET/hello.txt - --region us-east-2   # works: S3 through the gateway endpoint
curl -m 5 https://aws.amazon.com                                 # times out: no internet path
exit
```

Keep `--region us-east-2` on the S3 command. Without it the CLI may try the us-east-1 S3 address, which the endpoint in Ohio doesn't cover, and it will hang.

Now switch NAT on, test, and switch it straight off again:

```bash
terraform apply -var enable_nat=true
# reconnect with the same eval command, run the curl again: it works now
terraform apply -var enable_nat=false
```

Finish with:

```bash
terraform destroy
../scripts/check-leftovers.sh
```

## Screenshots

![VPC resource map](screenshots/01-resource-map.png)

![Private instance reads S3 but the internet is blocked](screenshots/01-private-s3-works-internet-blocked.png)

![NAT turned on, internet works](screenshots/01-nat-on-curl-works.png)

![Flow logs](screenshots/01-flow-logs.png)

## Walkthrough

**`main.tf`** calls `../modules/vpc` with four switches, then adds a test bucket and a test instance.

**`modules/vpc/main.tf`**, top to bottom:
- **`aws_vpc`**: the 10.0.0.0/16 network. DNS hostnames are on so endpoints and instances get DNS names.
- **`aws_subnet.public` / `.private`**: `count = 2` makes one per AZ. `cidrsubnet(var.cidr, 8, n)` carves /24s: public 10.0.0.0/24 and 10.0.1.0/24, private 10.0.10.0/24 and 10.0.11.0/24.
- **`aws_internet_gateway` + `aws_route.public_internet`**: the 0.0.0.0/0 → IGW route is the **only** thing that makes a subnet public.
- **`aws_route_table.private`**: no internet route at all, unless NAT is on.
- **NAT (`count = var.enable_nat ? 1 : 0`)**: an Elastic IP plus a NAT gateway in a public subnet, and a 0.0.0.0/0 route from the private table. `count` with a condition is how Terraform makes something optional. In real production you'd run one NAT per AZ so losing an AZ doesn't cut off the others; one is enough for a test.
- **`aws_vpc_endpoint.s3`**: a free *gateway* endpoint. It adds an S3 route to the route tables, so private instances reach S3 without internet or NAT.
- **EC2 Instance Connect Endpoint**: a free way to SSH into private instances with no bastion host, no public IP and no open port to the internet. Its security group may only send SSH into the VPC.
- **Flow Logs**: written to an S3 bucket that deletes files after a day (`lifecycle_configuration`) and can be destroyed while full (`force_destroy`). S3 is cheaper than CloudWatch Logs for this.

**Test instance (`main.tf`)**:
- An **IAM role** with read access to just the test bucket, attached through an **instance profile**. No access keys anywhere.
- The **security group** allows SSH only from the endpoint's security group (a security-group reference, not an IP range).
- `credit_specification = "standard"` means the burstable t3 slows down instead of billing extra if it runs hot.
- `http_tokens = "required"` forces IMDSv2, which protects instance credentials from SSRF attacks.

## Interview questions this answers

- *What makes a subnet public?* A route to an internet gateway in its route table.
- *How do private instances get patches?* A NAT gateway in a public subnet, one per AZ for HA. Or keep them off the internet and use endpoints, like here.
- *How do you cut NAT data charges for S3 traffic?* An S3 gateway endpoint, which is free.
- *Security group vs NACL?* SGs are stateful and allow-only, at the instance. NACLs are stateless with allow and deny, at the subnet.
- *How do you reach a private instance with no bastion?* EC2 Instance Connect Endpoint or SSM Session Manager.

## What I learned

I learned more about how NAT gateways work and how to turn one on and off with a Terraform variable. I also learned that private EC2 instances can connect to S3 without the internet through an S3 gateway endpoint. The S3 gateway endpoint is free, so it's better to use that for S3 traffic rather than a NAT gateway. I used an EC2 Instance Connect Endpoint to connect to my private EC2 instance, even though it has no public IP.
