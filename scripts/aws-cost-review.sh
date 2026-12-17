#!/usr/bin/env bash
set -euo pipefail

if ! command -v aws >/dev/null 2>&1; then
  echo "AWS CLI is required."
  exit 1
fi

REGION="${1:-us-east-1}"

echo "Unassociated Elastic IPs:"
aws ec2 describe-addresses \
  --region "$REGION" \
  --query 'Addresses[?AssociationId==null].[PublicIp,AllocationId]' \
  --output table

echo "Stopped EC2 instances:"
aws ec2 describe-instances \
  --region "$REGION" \
  --filters Name=instance-state-name,Values=stopped \
  --query 'Reservations[].Instances[].{InstanceId:InstanceId,Name:Tags[?Key==`Name`].Value|[0],LaunchTime:LaunchTime}' \
  --output table

echo "EC2 instances missing required cost tags:"
aws ec2 describe-instances \
  --region "$REGION" \
  --filters Name=instance-state-name,Values=pending,running,stopped \
  --query 'Reservations[].Instances[?!(not_null(Tags[?Key==`Environment`].Value[0]) && not_null(Tags[?Key==`Project`].Value[0]) && not_null(Tags[?Key==`CostCenter`].Value[0]))].{InstanceId:InstanceId,Name:Tags[?Key==`Name`].Value|[0]}' \
  --output table
