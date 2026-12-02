#!/usr/bin/env bash
# Lists anything in your account that could use credits after a terraform destroy.
# Usage: ./scripts/check-leftovers.sh            (checks us-east-2)
#        ./scripts/check-leftovers.sh us-west-2  (checks another Region)
set -uo pipefail
REGION="${1:-us-east-2}"
FOUND=0

check() { # $1 = label, $2 = command that prints one line per leftover
  local out
  out=$(eval "$2" 2>/dev/null | sed '/^None$/d;/^$/d')
  if [ -n "$out" ]; then
    FOUND=1
    echo "⚠️  $1:"
    echo "$out" | sed 's/^/     /'
  else
    echo "✅ $1: none"
  fi
}

echo "Checking $REGION (and global CloudFront)..."
check "EC2 instances (not terminated)" \
  "aws ec2 describe-instances --region $REGION --filters Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].[InstanceId,State.Name,Tags[?Key==\`Name\`]|[0].Value]' --output text"
check "NAT gateways" \
  "aws ec2 describe-nat-gateways --region $REGION --filter Name=state,Values=pending,available --query 'NatGateways[].[NatGatewayId,State]' --output text"
check "Elastic IPs" \
  "aws ec2 describe-addresses --region $REGION --query 'Addresses[].[PublicIp,AllocationId]' --output text"
check "Load balancers" \
  "aws elbv2 describe-load-balancers --region $REGION --query 'LoadBalancers[].[LoadBalancerName,State.Code]' --output text"
check "RDS databases" \
  "aws rds describe-db-instances --region $REGION --query 'DBInstances[].[DBInstanceIdentifier,DBInstanceStatus]' --output text"
check "RDS manual snapshots" \
  "aws rds describe-db-snapshots --region $REGION --snapshot-type manual --query 'DBSnapshots[].DBSnapshotIdentifier' --output text"
check "EBS volumes" \
  "aws ec2 describe-volumes --region $REGION --query 'Volumes[].[VolumeId,State,Size]' --output text"
check "Interface VPC endpoints (these bill hourly)" \
  "aws ec2 describe-vpc-endpoints --region $REGION --filters Name=vpc-endpoint-type,Values=Interface --query 'VpcEndpoints[].[VpcEndpointId,ServiceName]' --output text"
check "CloudFront distributions" \
  "aws cloudfront list-distributions --query 'DistributionList.Items[].[Id,DomainName,Status]' --output text"
check "Secrets Manager secrets" \
  "aws secretsmanager list-secrets --region $REGION --query 'SecretList[].Name' --output text"
check "Customer managed KMS keys (enabled)" \
  "for k in \$(aws kms list-keys --region $REGION --query 'Keys[].KeyId' --output text); do aws kms describe-key --region $REGION --key-id \$k --query 'KeyMetadata.[KeyId,KeyManager,KeyState]' --output text; done | awk '\$2==\"CUSTOMER\" && \$3==\"Enabled\"'"

echo
echo "Anything still tagged Project=saa-labs (project 00 is supposed to stay):"
aws resourcegroupstaggingapi get-resources --region "$REGION" --tag-filters Key=Project,Values=saa-labs \
  --query 'ResourceTagMappingList[].[ResourceARN,Tags[?Key==`Lab`]|[0].Value]' --output text 2>/dev/null | sed '/^None$/d;s/^/     /'
echo "     (AWS can keep listing a deleted resource here for a while. Only the ⚠️ lines above cost anything.)"

echo
if [ "$FOUND" -eq 0 ]; then
  echo "All clear: nothing above is using credits."
else
  echo "Something is still running. Go back to that project's folder and run terraform destroy,"
  echo "or delete it in the console if you created it by hand."
  exit 1
fi
