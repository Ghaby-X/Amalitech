"""Find "zombie assets" - resources that cost money and do nothing - and price them.

Checks (one region):
- EBS volumes not attached to anything;
- Elastic IPs not associated with anything (every public IPv4 is billed hourly);
- running instances whose CPU stayed below --cpu-threshold over --lookback-hours
  (Auto Scaling group members are skipped: their scaling policy sizes them);
- stopped instances, which still pay for their volumes.

Prices come from the AWS Price List API, so the monthly figures match the region.

Usage: python3 zombie_report.py --region eu-north-1 [--lookback-hours 24] [--out-dir reports/x]
Writes zombie-report.json and zombie-report.md when --out-dir is given.
"""

from __future__ import annotations

import argparse
import json
import os
from datetime import datetime, timedelta, timezone
from functools import lru_cache

import boto3

HOURS_PER_MONTH = 730
PUBLIC_IPV4_PER_HOUR = 0.005  # same in every commercial region

session = boto3.session.Session()


def tags_of(resource: dict) -> dict[str, str]:
    return {t["Key"]: t["Value"] for t in resource.get("Tags", [])}


def _on_demand_usd(filters: dict[str, str]) -> float | None:
    """First On-Demand USD price for a Price List product matching the filters."""
    pricing = session.client("pricing", region_name="us-east-1")
    resp = pricing.get_products(
        ServiceCode="AmazonEC2",
        Filters=[{"Type": "TERM_MATCH", "Field": k, "Value": v} for k, v in filters.items()],
        MaxResults=1,
    )
    for raw in resp["PriceList"]:
        terms = json.loads(raw)["terms"]["OnDemand"]
        for term in terms.values():
            for dim in term["priceDimensions"].values():
                return float(dim["pricePerUnit"]["USD"])
    return None


@lru_cache
def instance_hourly(region: str, instance_type: str) -> float | None:
    return _on_demand_usd({
        "regionCode": region,
        "instanceType": instance_type,
        "operatingSystem": "Linux",
        "tenancy": "Shared",
        "preInstalledSw": "NA",
        "capacitystatus": "Used",
    })


@lru_cache
def ebs_gb_month(region: str, volume_type: str) -> float | None:
    return _on_demand_usd({"regionCode": region, "productFamily": "Storage", "volumeApiName": volume_type})


def avg_cpu(cw, instance_id: str, start: datetime, end: datetime) -> float | None:
    resp = cw.get_metric_statistics(
        Namespace="AWS/EC2",
        MetricName="CPUUtilization",
        Dimensions=[{"Name": "InstanceId", "Value": instance_id}],
        StartTime=start,
        EndTime=end,
        Period=300,
        Statistics=["Average"],
    )
    points = [p["Average"] for p in resp["Datapoints"]]
    return round(sum(points) / len(points), 2) if points else None


def scan(region: str, lookback_hours: float, cpu_threshold: float) -> dict:
    ec2 = session.client("ec2", region_name=region)
    cw = session.client("cloudwatch", region_name=region)
    now = datetime.now(timezone.utc)
    findings = []

    def add(kind, resource_id, name, detail, monthly):
        findings.append({
            "Type": kind,
            "ResourceId": resource_id,
            "Name": name,
            "Detail": detail,
            "MonthlyUSD": round(monthly, 2) if monthly is not None else None,
        })

    for page in ec2.get_paginator("describe_volumes").paginate(
        Filters=[{"Name": "status", "Values": ["available"]}]
    ):
        for v in page["Volumes"]:
            price = ebs_gb_month(region, v["VolumeType"])
            age_d = (now - v["CreateTime"]).days
            add("Unattached EBS volume", v["VolumeId"], tags_of(v).get("Name", ""),
                f'{v["Size"]} GiB {v["VolumeType"]}, unattached, {age_d} d old',
                v["Size"] * price if price is not None else None)

    for a in ec2.describe_addresses()["Addresses"]:
        if not a.get("AssociationId"):
            add("Unassociated Elastic IP", a["AllocationId"], tags_of(a).get("Name", ""),
                f'{a["PublicIp"]}, not associated', PUBLIC_IPV4_PER_HOUR * HOURS_PER_MONTH)

    start = now - timedelta(hours=lookback_hours)
    for page in ec2.get_paginator("describe_instances").paginate(
        Filters=[{"Name": "instance-state-name", "Values": ["running", "stopped"]}]
    ):
        for r in page["Reservations"]:
            for i in r["Instances"]:
                tags = tags_of(i)
                name = tags.get("Name", "")
                itype = i["InstanceType"]
                # Auto Scaling group members are sized by the group's scaling
                # policy; an under-used group shows up as over-provisioned
                # capacity, not as individual zombies.
                if "aws:autoscaling:groupName" in tags:
                    continue
                if i["State"]["Name"] == "stopped":
                    add("Stopped instance", i["InstanceId"], name,
                        f"{itype}, stopped - its EBS volumes are still billed", None)
                    continue
                cpu = avg_cpu(cw, i["InstanceId"], start, now)
                if cpu is not None and cpu < cpu_threshold:
                    price = instance_hourly(region, itype)
                    add("Idle EC2 instance", i["InstanceId"], name,
                        f"{itype}, avg CPU {cpu}% over {lookback_hours:g} h",
                        price * HOURS_PER_MONTH if price is not None else None)

    total = round(sum(f["MonthlyUSD"] or 0 for f in findings), 2)
    return {
        "region": region,
        "scanned_at": now.isoformat(timespec="seconds"),
        "lookback_hours": lookback_hours,
        "cpu_threshold_percent": cpu_threshold,
        "findings": findings,
        "estimated_monthly_waste_usd": total,
    }


def to_markdown(report: dict) -> str:
    lines = [
        f"# Zombie asset report - {report['region']}",
        "",
        f"Scanned {report['scanned_at']}. Idle = average CPU below "
        f"{report['cpu_threshold_percent']}% over {report['lookback_hours']:g} h.",
        "",
        "| Type | Resource | Name | Detail | Est. $/month |",
        "|---|---|---|---|---|",
    ]
    for f in report["findings"]:
        cost = f"{f['MonthlyUSD']:.2f}" if f["MonthlyUSD"] is not None else "-"
        lines.append(f"| {f['Type']} | `{f['ResourceId']}` | {f['Name']} | {f['Detail']} | {cost} |")
    lines += ["", f"**Estimated waste: ${report['estimated_monthly_waste_usd']:.2f}/month**", ""]
    return "\n".join(lines)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--region", required=True)
    p.add_argument("--lookback-hours", type=float, default=24)
    p.add_argument("--cpu-threshold", type=float, default=5.0)
    p.add_argument("--out-dir")
    args = p.parse_args()

    report = scan(args.region, args.lookback_hours, args.cpu_threshold)
    md = to_markdown(report)
    print(md)
    if args.out_dir:
        os.makedirs(args.out_dir, exist_ok=True)
        with open(os.path.join(args.out_dir, "zombie-report.json"), "w") as f:
            json.dump(report, f, indent=2)
            f.write("\n")
        with open(os.path.join(args.out_dir, "zombie-report.md"), "w") as f:
            f.write(md)


if __name__ == "__main__":
    main()
