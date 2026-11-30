"""Garbage-collect unattached ("available") EBS volumes.

Safe by default:
- dry run unless --apply (CLI) or DRY_RUN=false (Lambda);
- only volumes older than --min-age-hours, so a volume detached for a moment
  during maintenance isn't caught;
- volumes tagged DoNotDelete=true are never touched;
- --scope-tag Key=Value limits the run to matching volumes (in a shared account,
  scope it to what you own);
- --snapshot takes a final snapshot before deleting, so a mistake is recoverable.

CLI:    python3 ebs_gc.py --region eu-north-1 [--apply] [--snapshot] [--scope-tag Project=x]
Lambda: handler(event, context); settings from environment variables, an event
        key "dry_run" overrides DRY_RUN.
"""

from __future__ import annotations

import argparse
import json
import logging
import os
from datetime import datetime, timezone

import boto3
from botocore.exceptions import ClientError

log = logging.getLogger("ebs_gc")
log.setLevel(logging.INFO)

PROTECT_TAG = "DoNotDelete"


def tags_of(resource: dict) -> dict[str, str]:
    return {t["Key"]: t["Value"] for t in resource.get("Tags", [])}


def select_candidates(
    volumes: list[dict],
    now: datetime,
    min_age_hours: float,
    scope_tags: dict[str, str] | None = None,
    protect_tag: str = PROTECT_TAG,
) -> tuple[list[dict], list[dict]]:
    """Split unattached volumes into (delete, skip), each with a reason."""
    delete, skip = [], []
    for v in volumes:
        tags = tags_of(v)
        age_h = (now - v["CreateTime"]).total_seconds() / 3600
        item = {
            "VolumeId": v["VolumeId"],
            "SizeGiB": v["Size"],
            "VolumeType": v["VolumeType"],
            "AgeHours": round(age_h, 1),
            "Name": tags.get("Name", ""),
        }
        if v.get("State") != "available" or v.get("Attachments"):
            skip.append({**item, "Reason": "attached"})
        elif tags.get(protect_tag, "").lower() == "true":
            skip.append({**item, "Reason": f"tagged {protect_tag}=true"})
        elif scope_tags and any(tags.get(k) != val for k, val in scope_tags.items()):
            skip.append({**item, "Reason": "outside scope"})
        elif age_h < min_age_hours:
            skip.append({**item, "Reason": f"younger than {min_age_hours}h"})
        else:
            delete.append({**item, "Reason": "unattached"})
    return delete, skip


def list_unattached(ec2) -> list[dict]:
    volumes = []
    for page in ec2.get_paginator("describe_volumes").paginate(
        Filters=[{"Name": "status", "Values": ["available"]}]
    ):
        volumes.extend(page["Volumes"])
    return volumes


def collect(
    region: str,
    apply: bool,
    min_age_hours: float,
    scope_tags: dict[str, str] | None,
    snapshot: bool,
) -> dict:
    ec2 = boto3.client("ec2", region_name=region)
    now = datetime.now(timezone.utc)
    delete, skip = select_candidates(list_unattached(ec2), now, min_age_hours, scope_tags)

    for item in delete:
        vid = item["VolumeId"]
        if not apply:
            item["Action"] = "would delete (dry run)"
            continue
        try:
            if snapshot:
                snap = ec2.create_snapshot(
                    VolumeId=vid,
                    Description=f"ebs_gc final snapshot of {vid}",
                    TagSpecifications=[{
                        "ResourceType": "snapshot",
                        "Tags": [
                            {"Key": "CreatedBy", "Value": "ebs_gc"},
                            {"Key": "SourceVolume", "Value": vid},
                        ],
                    }],
                )
                item["SnapshotId"] = snap["SnapshotId"]
                ec2.get_waiter("snapshot_completed").wait(
                    SnapshotIds=[snap["SnapshotId"]],
                    WaiterConfig={"Delay": 15, "MaxAttempts": 40},
                )
            ec2.delete_volume(VolumeId=vid)
            item["Action"] = "deleted"
        except ClientError as err:
            # e.g. attached between the listing and the delete
            item["Action"] = f"failed: {err.response['Error']['Code']}"

    freed = sum(i["SizeGiB"] for i in delete if i.get("Action") == "deleted")
    return {
        "region": region,
        "dry_run": not apply,
        "checked_at": now.isoformat(timespec="seconds"),
        "min_age_hours": min_age_hours,
        "scope_tags": scope_tags or {},
        "candidates": delete,
        "skipped": skip,
        "deleted_gib": freed,
    }


def parse_tags(pairs: list[str]) -> dict[str, str]:
    out = {}
    for pair in pairs:
        key, sep, value = pair.partition("=")
        if not sep or not key:
            raise ValueError(f"expected Key=Value, got {pair!r}")
        out[key] = value
    return out


def handler(event, _context):
    env = os.environ
    dry_run = event.get("dry_run", env.get("DRY_RUN", "true").lower() != "false")
    result = collect(
        region=env.get("AWS_REGION", "eu-north-1"),
        apply=not dry_run,
        min_age_hours=float(env.get("MIN_AGE_HOURS", "24")),
        scope_tags=parse_tags(env.get("SCOPE_TAGS", "").split(",")) if env.get("SCOPE_TAGS") else None,
        snapshot=env.get("SNAPSHOT_BEFORE_DELETE", "true").lower() == "true",
    )
    log.info(json.dumps(result, default=str))
    return result


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--region", required=True)
    p.add_argument("--apply", action="store_true", help="delete (default is a dry run)")
    p.add_argument("--min-age-hours", type=float, default=24)
    p.add_argument("--scope-tag", action="append", default=[], metavar="KEY=VALUE")
    p.add_argument("--snapshot", action="store_true", help="snapshot each volume before deleting it")
    p.add_argument("--output", help="also write the JSON report to this file")
    args = p.parse_args()

    result = collect(args.region, args.apply, args.min_age_hours, parse_tags(args.scope_tag) or None, args.snapshot)
    text = json.dumps(result, indent=2, default=str)
    print(text)
    if args.output:
        with open(args.output, "w") as f:
            f.write(text + "\n")


if __name__ == "__main__":
    main()
