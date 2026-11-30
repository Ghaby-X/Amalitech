#!/usr/bin/env bash
# Removes everything seed-waste.sh and the EBS garbage collector left behind,
# none of which is in Terraform state:
#   - instances, volumes (including the DoNotDelete one) and Elastic IPs tagged
#     Project=lab-dom13-cost-detective that aren't managed by the Auto Scaling group
#   - the final snapshots ebs_gc.py took (tag CreatedBy=ebs_gc)
# Run it before `terraform destroy`.
#
# AWS credentials come from the environment.
# Usage: cleanup-waste.sh <region>
set -euo pipefail

region="${1:?usage: $0 <region>}"
project="lab-dom13-cost-detective"
ec2() { aws ec2 --region "$region" "$@"; }

# JMESPath literals use backticks inside single quotes:
# shellcheck disable=SC2016
instances="$(ec2 describe-instances \
  --filters "Name=tag:Project,Values=$project" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[] | [?!(Tags[?Key==`aws:autoscaling:groupName`])].InstanceId' --output text)"
if [[ -n "$instances" ]]; then
  echo "Terminating instances: $instances"
  # shellcheck disable=SC2086
  ec2 terminate-instances --instance-ids $instances > /dev/null
  # shellcheck disable=SC2086
  ec2 wait instance-terminated --instance-ids $instances
fi

for alloc in $(ec2 describe-addresses --filters "Name=tag:Project,Values=$project" \
  --query 'Addresses[].AllocationId' --output text); do
  echo "Releasing Elastic IP $alloc"
  ec2 release-address --allocation-id "$alloc"
done

for vol in $(ec2 describe-volumes \
  --filters "Name=tag:Project,Values=$project" Name=status,Values=available \
  --query 'Volumes[].VolumeId' --output text); do
  echo "Deleting volume $vol"
  ec2 delete-volume --volume-id "$vol"
done

for snap in $(ec2 describe-snapshots --owner-ids self --filters Name=tag:CreatedBy,Values=ebs_gc \
  --query 'Snapshots[].SnapshotId' --output text); do
  echo "Deleting snapshot $snap"
  ec2 delete-snapshot --snapshot-id "$snap"
done

echo "Waste removed."
