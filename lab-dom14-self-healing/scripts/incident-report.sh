#!/usr/bin/env bash
# Collects the evidence for one incident into a report folder:
#   alarm-history.json      every alarm state change since <start>
#   remediation.log         the remediation Lambda's REMEDIATION lines
#   ssm-commands.json       the Run Command restarts it sent, with output
#   asg-activity.json       scaling activity (scale-out on CPU saturation)
#   1-latency.png ...       the Golden Signals over the incident window
#   timeline.md             the key timestamps, start to recovery
#
# Usage: incident-report.sh <out-dir> <start ISO-8601, e.g. 2026-12-06T19:30:00Z> [end, default now]
# AWS credentials come from the environment.
set -euo pipefail

lab_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tf="$lab_dir/terraform/environments/sandbox"
out="${1:?usage: $0 <out-dir> <start>}"
start="${2:?usage: $0 <out-dir> <start>}"
mkdir -p "$out"

region="$(terraform -chdir="$tf" output -raw region)"
log_group="$(terraform -chdir="$tf" output -raw remediation_log_group)"
end="${3:-$(date -u +%FT%TZ)}"
start_ms=$(( $(date -d "$start" +%s) * 1000 ))
end_ms=$(( $(date -d "$end" +%s) * 1000 ))

since() { # <field>: keep JSON list items whose <field> lies between $start and $end
  python3 -c '
import json, sys
from datetime import datetime, timezone
utc = lambda t: datetime.fromisoformat(t.replace("Z", "+00:00")).astimezone(timezone.utc)
t0, t1, field = utc(sys.argv[1]), utc(sys.argv[2]), sys.argv[3]
print(json.dumps([i for i in json.load(sys.stdin) if t0 <= utc(i[field]) <= t1], indent=2))
' "$start" "$end" "$1"
}

for alarm in $(aws cloudwatch describe-alarms --region "$region" --alarm-name-prefix techstream \
  --query 'MetricAlarms[].AlarmName' --output text); do
  aws cloudwatch describe-alarm-history --region "$region" --alarm-name "$alarm" \
    --history-item-type StateUpdate --start-date "$start" --end-date "$end" \
    --query 'AlarmHistoryItems[].{time:Timestamp,alarm:AlarmName,summary:HistorySummary}' --output json
done | jq -s 'add | sort_by(.time)' > "$out/alarm-history.json"

aws logs filter-log-events --region "$region" --log-group-name "$log_group" \
  --start-time "$start_ms" --end-time "$end_ms" --filter-pattern '"REMEDIATION"' \
  --query 'events[].message' --output json | jq -r '.[]' > "$out/remediation.log"

# Filtered by real time in Python: the API returns local-offset timestamps,
# which don't compare correctly as text.
aws ssm list-commands --region "$region" \
  --query "Commands[?starts_with(Comment, 'self-healing')].{id:CommandId,comment:Comment,requested:RequestedDateTime,status:Status,targets:TargetCount,completed:CompletedCount}" \
  --output json | since requested > "$out/ssm-commands.json"
for id in $(jq -r '.[].id' "$out/ssm-commands.json"); do
  aws ssm list-command-invocations --region "$region" --command-id "$id" --details \
    --query 'CommandInvocations[].{instance:InstanceId,status:Status,output:CommandPlugins[0].Output}' \
    --output json > "$out/ssm-$id.json"
done

aws autoscaling describe-scaling-activities --region "$region" --auto-scaling-group-name techstream \
  --query "Activities[].{start:StartTime,status:StatusCode,description:Description,cause:Cause}" \
  --output json | since start > "$out/asg-activity.json"

"$lab_dir/scripts/render-signals.sh" "$out" "$(date -u -d "$start -10 minutes" +%FT%TZ)" "$end" > /dev/null

python3 - "$out" "$start" "$lab_dir/reports/chaos-runs.log" "$end" > "$out/timeline.md" <<'PY'
import json, re, sys
from datetime import datetime, timezone
out, start, chaos_log, end = sys.argv[1:5]
def utc(t):
    return datetime.fromisoformat(t.replace("Z", "+00:00")).astimezone(timezone.utc)
t0, t1 = utc(start), utc(end)
rows = []
for line in open(chaos_log):
    m = re.match(r"(\S+Z)\s+chaos (\w+)", line)
    if m and t0 <= utc(m[1]) <= t1:
        rows.append((utc(m[1]), f"chaos.sh {m[2]} injected"))
for a in json.load(open(f"{out}/alarm-history.json")):
    rows.append((utc(a["time"]), f"{a['alarm']}: {a['summary']}"))
for c in json.load(open(f"{out}/ssm-commands.json")):
    rows.append((utc(c["requested"]), f"SSM rolling restart: {c['status']} ({c['completed']}/{c['targets']} instances)"))
for line in open(f"{out}/remediation.log"):
    try:
        e = json.loads(line)
    except ValueError:
        continue
    if e.get("REMEDIATION") == "done" and "duration_s" in e:
        rows.append((None, f"remediation Lambda finished in {e['duration_s']} s"))
for a in json.load(open(f"{out}/asg-activity.json")):
    rows.append((utc(a["start"]), f"Auto Scaling: {a['description']}"))
print("# Incident timeline\n\n| Time (UTC) | Event |\n|---|---|")
timed = sorted(r for r in rows if r[0])
for t, e in timed:
    print(f"| {t:%H:%M:%S} | {e} |")
for t, e in rows:
    if t is None:
        print(f"| | {e} |")
PY

echo "Report written to $out"
