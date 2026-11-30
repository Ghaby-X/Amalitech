# Basic cost optimization in AWS: a practical guide

Work through it in order. Each step has something you can run or click today.
The order matters: you can't cut what you can't see, and cleanup without
governance just grows back.

1. [See the spend](#1-see-the-spend)
2. [Find and remove waste](#2-find-and-remove-waste)
3. [Rightsize](#3-rightsize)
4. [Buy compute the cheap way](#4-buy-compute-the-cheap-way)
5. [Design for cost](#5-design-for-cost)
6. [Govern](#6-govern)
7. [Automate and review](#7-automate-and-review)

---

## 1. See the spend

**Cost Explorer.** Billing console → Cost Explorer. Group by **Service**, then
by **Usage type** for the top services. Usage type is where waste shows: for
example `PublicIPv4:IdleAddress` (unused Elastic IPs) or
`EBS:VolumeUsage.gp2` (old volume type).

```bash
# Last full month by service, biggest first
aws ce get-cost-and-usage --time-period Start=2026-11-01,End=2026-12-01 \
  --granularity MONTHLY --metrics UnblendedCost \
  --group-by Type=DIMENSION,Key=SERVICE \
  --query 'ResultsByTime[0].Groups[].[Keys[0],Metrics.UnblendedCost.Amount]' --output text | sort -k2 -rn | head
```

**Budgets.** Set one before anything else, with two alerts:
- *forecasted* spend over 100% of the limit (the early warning);
- *actual* spend over 80% (the backstop).

Send them to an SNS topic, not just an email, so a chat channel or an
automated action can subscribe later.

**Cost Anomaly Detection.** Turn it on (it's free). It catches spikes,
like a runaway Lambda or an instance left on over a weekend, which a monthly
budget only notices weeks later.

**Tags.** Decide on `CostCenter` (who pays), `Owner` (who to ask) and
`Environment`. Activate them as **cost allocation tags** in the Billing
console. Until you do, they don't appear in Cost Explorer.

## 2. Find and remove waste

These are "zombie" assets: they cost money and do nothing. Look in every region
you use.

| Zombie | Why it costs | Find it |
|---|---|---|
| Unattached EBS volume | Billed per GB-month whether attached or not | `aws ec2 describe-volumes --filters Name=status,Values=available` |
| Unassociated Elastic IP | Every public IPv4 is $0.005/h (~$3.65/month) | `aws ec2 describe-addresses --query 'Addresses[?AssociationId==null]'` |
| Idle instance | Full price at ~0% CPU | CloudWatch `CPUUtilization` average < 5% over 7-14 days; Compute Optimizer "Idle" |
| Stopped instance | No compute charge, but its volumes and IPs are still billed | `--filters Name=instance-state-name,Values=stopped` |
| Old snapshots and AMIs | Billed per GB-month, forever | `aws ec2 describe-snapshots --owner-ids self`, check `StartTime` |
| Idle load balancers / NAT gateways | Hourly charge with no traffic | CloudWatch `RequestCount` / `BytesOutToDestination` near 0 |
| Unread logs | Default log group retention is *never expire* | `aws logs describe-log-groups --query 'logGroups[?!retentionInDays].logGroupName'` |

How to remove safely:
1. **Report first.** Run a dry run and send the list to the owners (the `Owner`
   tag). In this lab that's [`audit/zombie_report.py`](../audit/zombie_report.py).
2. **Keep a way back.** Snapshot volumes before deleting them. A snapshot costs
   less than a live volume.
3. **Respect opt-outs.** Never delete anything tagged `DoNotDelete=true`, and
   give a grace period: only collect volumes that have been unattached for at
   least a day.
4. **Automate.** Run the cleanup on a schedule, limited by IAM to what you own,
   as this lab's [`ebs_gc.py`](../audit/ebs_gc.py) Lambda is.

```bash
python3 audit/ebs_gc.py --region eu-north-1 --scope-tag Project=my-app          # dry run
python3 audit/ebs_gc.py --region eu-north-1 --scope-tag Project=my-app --apply --snapshot
```

## 3. Rightsize

- **Compute Optimizer:** turn it on (free). It suggests smaller instance types,
  EBS volume types and Lambda memory sizes based on real usage. The first
  results need at least 30 hours of metrics; they're reliable after about 14
  days.
- **Move to Graviton (arm64)** where the software allows: around 20% cheaper
  per hour than comparable x86 instances, often with better performance. Most
  interpreted runtimes (Node.js, Python, Java) need no code changes.
- **gp2 → gp3:** about 20% cheaper for the same size, with 3,000 IOPS included.
  It's an online change with no downtime:
  `aws ec2 modify-volume --volume-id vol-... --volume-type gp3`.
- **Lambda:** use arm64 and tune memory (Lambda Power Tuning). More memory can
  be cheaper if it shortens the run enough.
- **Rightsize before buying commitments.** Otherwise you commit to paying for
  oversized capacity.

## 4. Buy compute the cheap way

| Option | Discount vs On-Demand | Use for |
|---|---|---|
| **Spot** | Up to ~90% | Stateless, fault-tolerant work: web tiers behind a load balancer, batch, CI, containers |
| **Savings Plans** (Compute) | Up to ~66% | The steady baseline you'll run for 1-3 years, across instance families, regions, Fargate and Lambda |
| **Reserved Instances** | Up to ~72% | Specific steady databases (RDS, ElastiCache, OpenSearch) |
| On-Demand | - | Spiky or short-lived work, and the small base that must never be interrupted |

**The Spot pattern:** an Auto Scaling group with a *Mixed Instances Policy*.
This lab's group is [`spot_asg`](../terraform/modules/compute/spot_asg/main.tf).
- `on_demand_base_capacity = 1`: a floor that survives a Spot interruption.
- `on_demand_percentage_above_base_capacity = 0`: everything above the floor
  is Spot.
- `spot_allocation_strategy = "price-capacity-optimized"`: launches from the
  pools least likely to be interrupted, then by price.
- **Several instance types** (5 or more) across **several AZs**: more pools
  mean fewer interruptions.
- `capacity_rebalance = true`, plus a short deregistration delay on the load
  balancer: instances are replaced before the 2-minute notice runs out.

**Savings Plans:** check what Cost Explorer → Savings Plans →
*Recommendations* suggests, and commit to less than the steady minimum, not
the average.

## 5. Design for cost

- **Avoid NAT gateways where you can.** Each is about $33/month plus $0.045
  per GB. Use free **S3 and DynamoDB gateway endpoints**, and interface
  endpoints only for services you call a lot.
- **Data transfer:** keep chatty services in the same AZ, put CloudFront in
  front of public content, and don't cross regions without a reason.
- **S3:** set lifecycle rules (to Infrequent Access or Glacier, then expire),
  use Intelligent-Tiering for unknown access patterns, and expire old object
  versions and incomplete multipart uploads.
- **Logs:** set retention on every log group (7-30 days for most), and
  sample debug logging.
- **Non-production environments:** switch them off out of hours (for example
  an EventBridge schedule that scales ASGs to 0 at night). Running 50 hours a
  week instead of 168 saves about 70%.
- **Managed and serverless services** (Lambda, Fargate, Aurora Serverless v2)
  scale to near zero for low or bursty traffic, so you stop paying for idle
  servers.

## 6. Govern

- **Tagging policy, in two layers:**
  - *Prevent:* an SCP (organization) or IAM explicit Deny that blocks launches
    without `CostCenter`.
  - *Detect:* an AWS Config `REQUIRED_TAGS` rule.
  - See [tagging-policy.md](tagging-policy.md).
- **Guardrails:** SCPs that restrict regions, and deny huge instance families
  (`p*`, `x*`, `u-*`) outside approved accounts.
- **Ownership:** every team has a budget and gets its own alerts. Cost is
  owned by whoever creates it.
- **AWS Config rules for waste:** `EC2_VOLUME_INUSE_CHECK`, `EIP_ATTACHED`,
  `REQUIRED_TAGS`. They run continuously and cost cents.

## 7. Automate and review

| When | What |
|---|---|
| Daily (automated) | Clean up unattached volumes; budget and anomaly alerts |
| Weekly | Look at the zombie report and the top 5 services' change in Cost Explorer |
| Monthly | Review Compute Optimizer recommendations, Savings Plans coverage and utilization, untagged spend |
| Quarterly | Revisit commitments, architecture hot spots (NAT, data transfer, logs) and budgets |

A simple target: **untagged spend under 5%**, **Savings Plans coverage of the
steady baseline above 70%**, and **no zombie older than a week**.
