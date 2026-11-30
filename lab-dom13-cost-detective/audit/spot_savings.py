"""What the Mixed Instances Policy actually saves.

Reads the Auto Scaling group's running instances (type, AZ, Spot or On-Demand),
prices each one - On-Demand from the Price List API, Spot from the current Spot
price in its AZ - and compares the fleet with the same instances all On-Demand.

Usage: python3 spot_savings.py --region eu-north-1 --asg <name> [--out-dir reports/x]
"""

from __future__ import annotations

import argparse
import json
import os
from datetime import datetime, timezone

import boto3

from zombie_report import HOURS_PER_MONTH, instance_hourly


def spot_price(ec2, instance_type: str, az: str) -> float:
    resp = ec2.describe_spot_price_history(
        InstanceTypes=[instance_type],
        AvailabilityZone=az,
        ProductDescriptions=["Linux/UNIX"],
        StartTime=datetime.now(timezone.utc),
    )
    return float(resp["SpotPriceHistory"][0]["SpotPrice"])


def analyse(region: str, asg_name: str) -> dict:
    asg = boto3.client("autoscaling", region_name=region)
    ec2 = boto3.client("ec2", region_name=region)

    group = asg.describe_auto_scaling_groups(AutoScalingGroupNames=[asg_name])["AutoScalingGroups"][0]
    dist = group["MixedInstancesPolicy"]["InstancesDistribution"]
    ids = [i["InstanceId"] for i in group["Instances"] if i["LifecycleState"] == "InService"]

    fleet = []
    if ids:
        for r in ec2.describe_instances(InstanceIds=ids)["Reservations"]:
            for i in r["Instances"]:
                itype, az = i["InstanceType"], i["Placement"]["AvailabilityZone"]
                lifecycle = i.get("InstanceLifecycle", "on-demand")
                od = instance_hourly(region, itype)
                paid = spot_price(ec2, itype, az) if lifecycle == "spot" else od
                fleet.append({
                    "InstanceId": i["InstanceId"],
                    "Type": itype,
                    "AZ": az,
                    "Lifecycle": lifecycle,
                    "OnDemandHourly": od,
                    "PaidHourly": paid,
                })

    od_total = sum(f["OnDemandHourly"] for f in fleet)
    paid_total = sum(f["PaidHourly"] for f in fleet)
    return {
        "region": region,
        "asg": asg_name,
        "checked_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "on_demand_base_capacity": dist["OnDemandBaseCapacity"],
        "on_demand_percentage_above_base": dist["OnDemandPercentageAboveBaseCapacity"],
        "spot_allocation_strategy": dist["SpotAllocationStrategy"],
        "fleet": fleet,
        "hourly_all_on_demand": round(od_total, 4),
        "hourly_mixed": round(paid_total, 4),
        "monthly_all_on_demand": round(od_total * HOURS_PER_MONTH, 2),
        "monthly_mixed": round(paid_total * HOURS_PER_MONTH, 2),
        "savings_percent": round(100 * (1 - paid_total / od_total), 1) if od_total else 0,
    }


def to_markdown(r: dict) -> str:
    lines = [
        f"# Spot savings - {r['asg']} ({r['region']})",
        "",
        f"Checked {r['checked_at']}. On-Demand base: {r['on_demand_base_capacity']}, "
        f"On-Demand above base: {r['on_demand_percentage_above_base']}%, "
        f"Spot strategy: `{r['spot_allocation_strategy']}`.",
        "",
        "| Instance | Type | AZ | Purchase option | On-Demand $/h | Paid $/h |",
        "|---|---|---|---|---|---|",
    ]
    for f in r["fleet"]:
        lines.append(f"| `{f['InstanceId']}` | {f['Type']} | {f['AZ']} | {f['Lifecycle']} | "
                     f"{f['OnDemandHourly']:.4f} | {f['PaidHourly']:.4f} |")
    lines += [
        "",
        "| | Hourly | Monthly (730 h) |",
        "|---|---|---|",
        f"| All On-Demand | ${r['hourly_all_on_demand']:.4f} | ${r['monthly_all_on_demand']:.2f} |",
        f"| Mixed (this ASG) | ${r['hourly_mixed']:.4f} | ${r['monthly_mixed']:.2f} |",
        f"| **Saving** | | **{r['savings_percent']}%** |",
        "",
    ]
    return "\n".join(lines)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--region", required=True)
    p.add_argument("--asg", required=True)
    p.add_argument("--out-dir")
    args = p.parse_args()

    report = analyse(args.region, args.asg)
    md = to_markdown(report)
    print(md)
    if args.out_dir:
        os.makedirs(args.out_dir, exist_ok=True)
        with open(os.path.join(args.out_dir, "spot-savings.json"), "w") as f:
            json.dump(report, f, indent=2)
            f.write("\n")
        with open(os.path.join(args.out_dir, "spot-savings.md"), "w") as f:
            f.write(md)


if __name__ == "__main__":
    main()
