#!/usr/bin/env bash
# Chaos script: injects a fault into the running TechStream web servers through
# SSM Run Command (the chaos switches only answer on 127.0.0.1).
#
#   chaos.sh errors [rate]    answer that share of /api/orders with HTTP 500 (default 0.5)
#   chaos.sh cpu [workers]    burn CPU (default 2 processes = both vCPUs of a t4g.small)
#   chaos.sh latency [ms]     add latency to /api/orders (default 800)
#   chaos.sh reset            clear every fault without a restart
#
# Faults live in the web server's memory, so the automated remediation (a
# service restart) clears them. Each run is appended to reports/chaos-runs.log.
#
# AWS credentials come from the environment.
set -euo pipefail

lab_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tf="$lab_dir/terraform/environments/sandbox"
action="${1:?usage: $0 <errors|cpu|latency|reset> [value]}"

case "$action" in
  errors)  path="/chaos/errors?rate=${2:-0.5}" ;;
  cpu)     path="/chaos/cpu?workers=${2:-2}" ;;
  latency) path="/chaos/latency?ms=${2:-800}" ;;
  reset)   path="/chaos/reset" ;;
  *) echo "unknown action: $action" >&2; exit 2 ;;
esac

region="$(terraform -chdir="$tf" output -raw region)"
asg="$(terraform -chdir="$tf" output -raw asg_name)"
# JMESPath literals use backticks inside single quotes:
# shellcheck disable=SC2016
mapfile -t ids < <(aws autoscaling describe-auto-scaling-groups --region "$region" \
  --auto-scaling-group-names "$asg" \
  --query 'AutoScalingGroups[0].Instances[?LifecycleState==`InService`].InstanceId' --output text | tr '\t' '\n')

cmd_id="$(aws ssm send-command --region "$region" --instance-ids "${ids[@]}" \
  --document-name AWS-RunShellScript --comment "chaos: $action" \
  --parameters "commands=[\"curl -s -X POST 'http://127.0.0.1:8080$path'\"]" \
  --query Command.CommandId --output text)"

aws ssm wait command-executed --region "$region" --command-id "$cmd_id" --instance-id "${ids[0]}" 2>/dev/null || true
sleep 2

{
  echo "$(date -u +%FT%TZ)  chaos $action -> ${ids[*]}"
  for id in "${ids[@]}"; do
    out="$(aws ssm get-command-invocation --region "$region" --command-id "$cmd_id" --instance-id "$id" \
      --query StandardOutputContent --output text 2>/dev/null || echo pending)"
    echo "  $id: $out"
  done
} | tee -a "$lab_dir/reports/chaos-runs.log"
