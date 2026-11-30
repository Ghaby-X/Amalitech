#!/usr/bin/env bash
# Plays the "previous team": creates the kind of waste an inherited account is
# full of, so the audit has something to find.
#   - 3 unattached gp3 volumes (one tagged DoNotDelete=true, which the garbage
#     collector must leave alone)
#   - 2 Elastic IPs not associated with anything
#   - 1 idle m7i.large instance, launched without a CostCenter tag
# Everything is tagged Project=lab-dom13-cost-detective so it can be found and
# cleaned up. IDs are written to reports/01-seed-waste/seeded.json.
#
# AWS credentials come from the environment.
# Usage: seed-waste.sh
set -euo pipefail

lab_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tf="$lab_dir/terraform/environments/sandbox"
project="lab-dom13-cost-detective"
out="$lab_dir/reports/01-seed-waste"
mkdir -p "$out"

region="$(terraform -chdir="$tf" output -raw region)"
subnet="$(terraform -chdir="$tf" output -json private_subnet_ids | jq -r '.[0]')"
az="$(aws ec2 describe-subnets --region "$region" --subnet-ids "$subnet" --query 'Subnets[0].AvailabilityZone' --output text)"

tags() { # Name [extra Key=Value ...] -> TagSpecification tag list
  local name="$1"; shift
  printf '{Key=Project,Value=%s},{Key=Name,Value=%s}' "$project" "$name"
  for kv in "$@"; do printf ',{Key=%s,Value=%s}' "${kv%%=*}" "${kv#*=}"; done
}

volume() { # name size [extra tags...]
  local name="$1" size="$2"; shift 2
  aws ec2 create-volume --region "$region" --availability-zone "$az" --size "$size" \
    --volume-type gp3 --encrypted \
    --tag-specifications "ResourceType=volume,Tags=[$(tags "$name" "$@")]" \
    --query VolumeId --output text
}

echo "Seeding waste in $region ($az)"
v1="$(volume zombie-data-old-app 50)"
v2="$(volume zombie-data-scratch 20)"
v3="$(volume zombie-data-legal-hold 10 DoNotDelete=true)"

e1="$(aws ec2 allocate-address --region "$region" --domain vpc \
  --tag-specifications "ResourceType=elastic-ip,Tags=[$(tags zombie-eip-old-bastion)]" \
  --query AllocationId --output text)"
e2="$(aws ec2 allocate-address --region "$region" --domain vpc \
  --tag-specifications "ResourceType=elastic-ip,Tags=[$(tags zombie-eip-old-nat)]" \
  --query AllocationId --output text)"

ami="$(aws ssm get-parameter --region "$region" \
  --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query Parameter.Value --output text)"
i1="$(aws ec2 run-instances --region "$region" --image-id "$ami" --instance-type m7i.large \
  --subnet-id "$subnet" --count 1 \
  --metadata-options HttpTokens=required \
  --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=8,VolumeType=gp3,Encrypted=true}' \
  --tag-specifications "ResourceType=instance,Tags=[$(tags zombie-idle-report-server)]" \
                       "ResourceType=volume,Tags=[$(tags zombie-idle-report-server)]" \
  --query 'Instances[0].InstanceId' --output text)"

jq -n --arg region "$region" --arg created "$(date -u +%FT%TZ)" \
  --arg v1 "$v1" --arg v2 "$v2" --arg v3 "$v3" --arg e1 "$e1" --arg e2 "$e2" --arg i1 "$i1" '{
    region: $region, created_at: $created,
    volumes: [
      {id: $v1, name: "zombie-data-old-app", size_gib: 50},
      {id: $v2, name: "zombie-data-scratch", size_gib: 20},
      {id: $v3, name: "zombie-data-legal-hold", size_gib: 10, protected: true}
    ],
    elastic_ips: [
      {id: $e1, name: "zombie-eip-old-bastion"},
      {id: $e2, name: "zombie-eip-old-nat"}
    ],
    instances: [{id: $i1, name: "zombie-idle-report-server", type: "m7i.large", cost_center_tag: false}]
  }' | tee "$out/seeded.json"
