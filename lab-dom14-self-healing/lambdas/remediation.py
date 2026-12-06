"""Automated remediation for the TechStream web tier.

Triggered by EventBridge on "CloudWatch Alarm State Change" to ALARM:
- error-rate alarm   -> rolling restart of the web service on every
                        in-service instance (SSM Run Command, one instance
                        at a time so the service never fully goes down);
- cpu-saturated alarm -> the same restart, plus scale the Auto Scaling group
                        out by one (up to its max size).

Every step is logged as a "REMEDIATION" JSON line, which the Golden Signals
dashboard shows. A human is paged by a separate escalation alarm only if the
error rate is still high after the remediation had time to work.

Environment: ASG_NAME, SERVICE_NAME, CPU_ALARM_NAME
"""

from __future__ import annotations

import json
import os
import time

import boto3

ssm = boto3.client("ssm")
autoscaling = boto3.client("autoscaling")

ASG_NAME = os.environ["ASG_NAME"]
SERVICE = os.environ.get("SERVICE_NAME", "techstream-web")
CPU_ALARM = os.environ.get("CPU_ALARM_NAME", "")


def log(step: str, **fields) -> None:
    print(json.dumps({"REMEDIATION": step, **fields}, default=str))


def in_service_instances() -> tuple[list[str], dict]:
    group = autoscaling.describe_auto_scaling_groups(AutoScalingGroupNames=[ASG_NAME])["AutoScalingGroups"][0]
    ids = [i["InstanceId"] for i in group["Instances"] if i["LifecycleState"] == "InService"]
    return ids, group


def restart_service(instance_ids: list[str]) -> dict:
    cmd = ssm.send_command(
        InstanceIds=instance_ids,
        DocumentName="AWS-RunShellScript",
        Comment=f"self-healing: restart {SERVICE}",
        MaxConcurrency="1",  # rolling: one instance at a time
        MaxErrors="0",
        TimeoutSeconds=120,
        Parameters={"commands": [
            f"systemctl restart {SERVICE}",
            "sleep 3",
            f"systemctl is-active {SERVICE}",
            "curl -s -o /dev/null -w 'health=%{http_code}\\n' http://127.0.0.1:8080/health",
        ]},
    )["Command"]
    command_id = cmd["CommandId"]
    log("restart-sent", command_id=command_id, instances=instance_ids)

    results = {}
    deadline = time.time() + 240
    while time.time() < deadline and len(results) < len(instance_ids):
        time.sleep(5)
        for iid in instance_ids:
            if iid in results:
                continue
            try:
                inv = ssm.get_command_invocation(CommandId=command_id, InstanceId=iid)
            except ssm.exceptions.InvocationDoesNotExist:
                continue
            if inv["Status"] in ("Success", "Failed", "Cancelled", "TimedOut"):
                results[iid] = {"status": inv["Status"], "output": inv["StandardOutputContent"].strip()}
    for iid in instance_ids:
        results.setdefault(iid, {"status": "Unknown (still running)"})
    return {"command_id": command_id, "results": results}


def scale_out(group: dict) -> dict:
    current, maximum = group["DesiredCapacity"], group["MaxSize"]
    if current >= maximum:
        return {"scaled": False, "reason": f"already at max size {maximum}"}
    autoscaling.set_desired_capacity(
        AutoScalingGroupName=ASG_NAME, DesiredCapacity=current + 1, HonorCooldown=False
    )
    return {"scaled": True, "from": current, "to": current + 1}


def handler(event, _context):
    detail = event.get("detail", {})
    alarm = detail.get("alarmName", "")
    state = detail.get("state", {}).get("value", "")
    log("triggered", alarm=alarm, state=state, reason=detail.get("state", {}).get("reason", ""))
    if state != "ALARM":
        log("skipped", why="alarm not in ALARM state")
        return {"action": "none"}

    started = time.time()
    ids, group = in_service_instances()
    outcome = {"alarm": alarm, "asg": ASG_NAME, "instances": ids}

    if ids:
        outcome["restart"] = restart_service(ids)
    else:
        outcome["restart"] = {"skipped": "no in-service instances"}

    if alarm == CPU_ALARM:
        outcome["scale_out"] = scale_out(group)

    outcome["duration_s"] = round(time.time() - started, 1)
    log("done", **outcome)
    return outcome
