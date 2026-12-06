#!/usr/bin/env bash
# Renders the four Golden Signals graphs as PNGs with CloudWatch's
# GetMetricWidgetImage API - the same metrics as the dashboard - for a time
# window, so the evidence doesn't depend on console access.
#
# Usage: render-signals.sh <out-dir> [start, e.g. -PT1H or 2026-12-06T18:00:00Z] [end]
# AWS credentials come from the environment.
set -euo pipefail

lab_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tf="$lab_dir/terraform/environments/sandbox"
out="${1:?usage: $0 <out-dir> [start] [end]}"
start="${2:--PT1H}"
end="${3:-P0D}"
mkdir -p "$out"

region="$(terraform -chdir="$tf" output -raw region)"
asg="$(terraform -chdir="$tf" output -raw asg_name)"
alb="$(aws elbv2 describe-load-balancers --region "$region" --names "$asg" \
  --query 'LoadBalancers[0].LoadBalancerArn' --output text | sed 's#.*:loadbalancer/##')"

render() { # name title metrics-json [extra-json]
  local name="$1" title="$2" metrics="$3" extra="${4:-{\}}"
  jq -n --arg t "$title" --arg s "$start" --arg e "$end" --argjson m "$metrics" --argjson x "$extra" \
    '{title:$t, start:$s, end:$e, period:60, width:900, height:420, metrics:$m, stat:"Average"} + $x' > "$out/.$name.json"
  aws cloudwatch get-metric-widget-image --region "$region" \
    --metric-widget "file://$out/.$name.json" --output-format png \
    --query MetricWidgetImage --output text | base64 -d > "$out/$name.png"
  rm -f "$out/.$name.json"
  echo "$out/$name.png"
}

render 1-latency "Latency - target response time (s), p90 with ML anomaly band" "$(jq -n --arg a "$alb" '[
  [{"expression":"ANOMALY_DETECTION_BAND(p90, 3)","id":"band","label":"p90 expected (ML band)","color":"#95a5a6"}],
  ["AWS/ApplicationELB","TargetResponseTime","LoadBalancer",$a,{"stat":"p50","label":"p50"}],
  ["AWS/ApplicationELB","TargetResponseTime","LoadBalancer",$a,{"stat":"p90","id":"p90","label":"p90"}],
  ["AWS/ApplicationELB","TargetResponseTime","LoadBalancer",$a,{"stat":"p99","label":"p99"}]]')"

render 2-traffic "Traffic - requests per minute, with ML anomaly band" "$(jq -n --arg a "$alb" '[
  [{"expression":"ANOMALY_DETECTION_BAND(req, 3)","id":"band","label":"expected (ML band)","color":"#95a5a6"}],
  ["AWS/ApplicationELB","RequestCount","LoadBalancer",$a,{"stat":"Sum","id":"req","label":"requests"}]]')"

render 3-errors "Errors - 5xx count and error rate (%)" "$(jq -n --arg a "$alb" '[
  [{"expression":"IF(requests > 0, 100 * FILL(errors, 0) / requests, 0)","id":"rate","label":"error rate (%)","yAxis":"right","color":"#d62728"}],
  ["AWS/ApplicationELB","HTTPCode_Target_5XX_Count","LoadBalancer",$a,{"stat":"Sum","id":"errors","label":"5xx count"}],
  ["AWS/ApplicationELB","RequestCount","LoadBalancer",$a,{"stat":"Sum","id":"requests","visible":false}]]')" \
  '{"annotations":{"horizontal":[{"value":5,"label":"alarm 5%","yAxis":"right","color":"#d62728"}]},"yAxis":{"right":{"min":0,"max":100}}}'

render 4-saturation "Saturation - CPU, memory, connections, instances" "$(jq -n --arg g "$asg" --arg a "$alb" '[
  ["AWS/EC2","CPUUtilization","AutoScalingGroupName",$g,{"label":"CPU % (avg)"}],
  ["TechStream","mem_used_percent","AutoScalingGroupName",$g,{"label":"memory % (avg)"}],
  ["AWS/ApplicationELB","ActiveConnectionCount","LoadBalancer",$a,{"stat":"Sum","label":"active connections","yAxis":"right"}],
  ["AWS/AutoScaling","GroupInServiceInstances","AutoScalingGroupName",$g,{"label":"instances in service","yAxis":"right"}]]')" \
  '{"annotations":{"horizontal":[{"value":80,"label":"CPU alarm 80%","color":"#ff7f0e"}]},"yAxis":{"left":{"min":0,"max":100},"right":{"min":0}}}'
