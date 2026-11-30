#!/usr/bin/env bash
# Shows the tagging policy blocking untagged launches. Assumes the developer
# role and calls RunInstances with --dry-run (nothing is launched) three times:
#   1. no CostCenter tag            -> denied
#   2. CostCenter=marketing (bad)   -> denied (value must match CC-*)
#   3. CostCenter=CC-1042           -> allowed (DryRunOperation)
# The denials' encoded messages are decoded to show which statement denied them.
# Output: reports/04-tag-policy/demo.txt
#
# AWS credentials come from the environment.
# Usage: tag-policy-demo.sh
set -uo pipefail

lab_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tf="$lab_dir/terraform/environments/sandbox"
out="$lab_dir/reports/04-tag-policy"
mkdir -p "$out"

region="$(terraform -chdir="$tf" output -raw region)"
role="$(terraform -chdir="$tf" output -raw developer_role_arn)"
subnet="$(terraform -chdir="$tf" output -json private_subnet_ids | jq -r '.[0]')"
ami="$(aws ssm get-parameter --region "$region" \
  --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64 \
  --query Parameter.Value --output text)"

creds="$(aws sts assume-role --role-arn "$role" --role-session-name tag-policy-demo \
  --query Credentials --output json)"

as_developer() {
  env -u AWS_PROFILE \
    AWS_ACCESS_KEY_ID="$(jq -r .AccessKeyId <<<"$creds")" \
    AWS_SECRET_ACCESS_KEY="$(jq -r .SecretAccessKey <<<"$creds")" \
    AWS_SESSION_TOKEN="$(jq -r .SessionToken <<<"$creds")" \
    "$@"
}

attempt() { # title [tag-spec...]
  local title="$1"; shift
  echo "## $title"
  local result
  result="$(as_developer aws ec2 run-instances --dry-run --region "$region" \
    --image-id "$ami" --instance-type t4g.small --subnet-id "$subnet" "$@" 2>&1)"
  if grep -q DryRunOperation <<<"$result"; then
    echo "ALLOWED - DryRunOperation: the request would have succeeded."
  elif grep -q UnauthorizedOperation <<<"$result"; then
    echo "DENIED - UnauthorizedOperation."
    local encoded
    encoded="$(grep -o 'Encoded authorization failure message: [^ ]*' <<<"$result" | awk '{print $NF}')"
    if [[ -n "$encoded" ]]; then
      aws sts decode-authorization-message --encoded-message "$encoded" --query DecodedMessage --output text |
        jq '{allowed: .allowed, explicitDeny: .explicitDeny, matchedStatements: [.matchedStatements.items[]?.statementId]}'
    fi
  else
    echo "UNEXPECTED: $result"
  fi
  echo
}

{
  echo "# Tagging policy check - $(date -u +%FT%TZ)"
  echo "Role: $role (RunInstances --dry-run, nothing is launched)"
  echo
  attempt "1. No CostCenter tag"
  attempt "2. CostCenter=marketing (wrong format)" \
    --tag-specifications 'ResourceType=instance,Tags=[{Key=CostCenter,Value=marketing}]' \
                         'ResourceType=volume,Tags=[{Key=CostCenter,Value=marketing}]'
  attempt "3. CostCenter=CC-1042" \
    --tag-specifications 'ResourceType=instance,Tags=[{Key=CostCenter,Value=CC-1042}]' \
                         'ResourceType=volume,Tags=[{Key=CostCenter,Value=CC-1042}]'
} | tee "$out/demo.txt"
