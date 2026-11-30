# Lab DOM13 - The "Cost Detective" Audit

This lab treats a shared AWS account as one inherited from a careless team. It
finds the waste, cleans it up, puts cost controls in place and shows a cheaper
way to run a stateless workload. Deliberately wasteful resources were planted
and then detected with AWS Config and a pricing-aware zombie report. A Boto3
garbage collector deleted the unattached EBS volumes, taking a snapshot of each
one first. A $50 budget alerts by email through SNS, and an IAM policy blocks
EC2 launches without a `CostCenter` tag. An Auto Scaling group with an
On-Demand base and Spot above it cost 63-68% less than running the same
instances all On-Demand.

Everything runs in **eu-north-1**, the one allowed region where this shared
account has no other team's AWS Config setup. Budgets, Cost Explorer and IAM
are account-wide.

![Architecture](architecture.png)

## Contents

| Path | Purpose |
|---|---|
| [`audit/`](audit) | Boto3 tools: `zombie_report.py` (find and price waste), `ebs_gc.py` (EBS garbage collector, CLI and Lambda), `spot_savings.py`, unit tests |
| [`scripts/`](scripts) | `seed-waste.sh`, `tag-policy-demo.sh`, `cleanup-waste.sh` |
| [`terraform/`](terraform) | `bootstrap/` (state bucket), `environments/sandbox/`, `modules/` |
| [`docs/cost-optimization-guide.md`](docs/cost-optimization-guide.md) | The end-to-end cost optimization guide |
| [`docs/tagging-policy.md`](docs/tagging-policy.md) | The `CostCenter` tagging policy: IAM policy, SCP version, Config rule |
| [`reports/`](reports), [`screenshots/`](screenshots) | Evidence |

## 1. Analysis and cleanup

### Planted waste ([`seed-waste.sh`](scripts/seed-waste.sh))

| Resource | Why it's waste |
|---|---|
| 3 unattached gp3 volumes (50, 20, 10 GiB) - the 10 GiB one tagged `DoNotDelete=true` | Billed per GB-month, attached or not |
| 2 unassociated Elastic IPs | Every public IPv4 address is $0.005/hour |
| 1 idle `m7i.large`, launched without a `CostCenter` tag | Full price at ~0% CPU |

### Detection

- **Cost Explorer**, grouped by usage type, over the account's six months of
  history ($154.22). It shows what the previous team left running:
  - public IPv4 addresses ($37.06);
  - load balancers ($27.32 + $12.07);
  - VPC interface endpoint hours ($17.78, the biggest item in November);
  - a NAT gateway ($4.73);
  - an idle public IPv4 address (`PublicIPv4:IdleAddress`).

  Data: [`reports/00-cost-explorer`](reports/00-cost-explorer). Cost Explorer
  lags by up to 24 hours, so the planted waste only appears there the next
  day.
- **Trusted Advisor:** its cost checks need a Business support plan. The
  account has Basic support, and the checks are locked (screenshot below).
- **AWS Config:** three managed rules flagged every planted resource within
  minutes:

  | Rule | Non-compliant |
  |---|---|
  | `EC2_VOLUME_INUSE_CHECK` | 3 volumes |
  | `EIP_ATTACHED` | 2 Elastic IPs |
  | `REQUIRED_TAGS` (CostCenter) | 5 resources |

- **[`zombie_report.py`](audit/zombie_report.py):** prices each finding with
  the AWS Price List API. Result: **$92.17/month of waste**, $78.18 of it the
  idle instance. Instances in an Auto Scaling group are skipped, because the
  group's scaling policy already sizes them. Report:
  [`reports/02-zombie-report`](reports/02-zombie-report).

### Garbage collection ([`ebs_gc.py`](audit/ebs_gc.py))

Deletes unattached EBS volumes. It is safe by default:
- it does a dry run unless `--apply` is given;
- a volume must have been unattached for a minimum time (24 hours by default);
- volumes tagged `DoNotDelete=true` are never touched;
- a scope tag limits it to what you own;
- `--snapshot` takes a final snapshot before deleting.

The same file runs as a Lambda every day on an EventBridge Scheduler
schedule. Its IAM policy only allows deleting volumes that carry the scope
tag.

| Run | Result |
|---|---|
| Scheduled Lambda, dry run (24 h grace period) | Nothing to delete yet: two volumes too new, one protected |
| CLI dry run (`--min-age-hours 0`) | Would delete `zombie-data-old-app` and `zombie-data-scratch`; skips `zombie-data-legal-hold` |
| CLI `--apply --snapshot` | **70 GiB deleted**, each after a snapshot; the protected volume kept |

Reports: [`reports/03-ebs-gc`](reports/03-ebs-gc).

## 2. Governance

- **Budget:** $50 a month for the account. Alerts go through a KMS-encrypted
  SNS topic to email:
  - **forecasted** spend over 100%: the early warning;
  - **actual** spend over 80%: the backstop.
- **Tagging policy:** see [`docs/tagging-policy.md`](docs/tagging-policy.md).
  - The account can't manage SCPs, so the preventive layer is an explicit
    IAM Deny on a developer role.
  - AWS Config `REQUIRED_TAGS` is the detective layer.
  - The SCP version is in the doc.

  [`tag-policy-demo.sh`](scripts/tag-policy-demo.sh) calls
  `RunInstances --dry-run` as the developer role (output in
  [`reports/04-tag-policy`](reports/04-tag-policy/demo.txt)):

  | Request | Result |
  |---|---|
  | No `CostCenter` | Denied (explicit deny) |
  | `CostCenter=marketing` | Denied (must match `CC-*`) |
  | `CostCenter=CC-1042` | Allowed |

## 3. Optimization architecture

An Auto Scaling group behind an ALB with a **Mixed Instances Policy**:
- 1 On-Demand instance as base capacity, and 100% Spot above it;
- `price-capacity-optimized` allocation;
- 5 Graviton instance types across 3 AZs;
- capacity rebalancing on.

The instances sit in private subnets with no NAT gateway. Packages come
through the free S3 gateway endpoint.
[`spot_savings.py`](audit/spot_savings.py) prices the live fleet:

| Fleet | All On-Demand | Mixed (this ASG) | Saving |
|---|---|---|---|
| 3 instances (1 On-Demand + 2 Spot) | $56.79/month | $21.10/month | **62.9%** |
| Scaled out to 5 (1 On-Demand + 4 Spot) | $97.60/month | $31.32/month | **67.9%** |

Every instance added by scaling out was Spot. Reports:
[`reports/05-spot-savings`](reports/05-spot-savings).

## Screenshots

| | |
|---|---|
| Cost Explorer: 6 months by usage type | ![](screenshots/cost-explorer-6-months-by-usage-type.jpg) |
| Cost Explorer: usage type breakdown | ![](screenshots/cost-explorer-usage-type-breakdown.jpg) |
| Trusted Advisor: cost checks locked on Basic support | ![](screenshots/trusted-advisor-basic-support-locked.jpg) |
| AWS Config rules: non-compliant resources | ![](screenshots/config-rules-noncompliant.jpg) |
| AWS Config: the unattached volumes | ![](screenshots/config-unattached-ebs-volumes.jpg) |
| Before garbage collection: 3 unattached volumes | ![](screenshots/ebs-unattached-before-gc.jpg) |
| After: only the `DoNotDelete` volume left | ![](screenshots/ebs-after-gc-only-protected-left.jpg) |
| Budget: $50 limit and current health | ![](screenshots/budget-50-usd-health.jpg) |
| Budget alerts: forecast > 100%, actual > 80% | ![](screenshots/budget-alerts-forecast-and-actual.jpg) |
| ASG Mixed Instances Policy | ![](screenshots/spot-asg-mixed-instances-policy.jpg) |
| Scaled out: 4 Spot + 1 On-Demand | ![](screenshots/spot-asg-scaled-out-instances.jpg) |

## Running it (live walkthrough)

AWS credentials and the alert email come from the environment, never the
code. Rebuilding takes about 10 minutes.

```bash
export AWS_PROFILE=...  TF_VAR_budget_alert_email=...
terraform -chdir=terraform/bootstrap init && terraform -chdir=terraform/bootstrap apply
terraform -chdir=terraform/environments/sandbox init && terraform -chdir=terraform/environments/sandbox apply

python3 -m venv audit/.venv && audit/.venv/bin/pip install -r audit/requirements.txt
scripts/seed-waste.sh                                                   # plant the waste
audit/.venv/bin/python audit/zombie_report.py --region eu-north-1 --lookback-hours 1
audit/.venv/bin/python audit/ebs_gc.py --region eu-north-1 --min-age-hours 0 \
  --scope-tag Project=lab-dom13-cost-detective [--apply --snapshot]
scripts/tag-policy-demo.sh
audit/.venv/bin/python audit/spot_savings.py --region eu-north-1 --asg lab-dom13-cost-web
```

Confirm the SNS email subscription so budget alerts arrive.

Teardown: `scripts/cleanup-waste.sh eu-north-1`, then `terraform destroy` in
`environments/sandbox` and `bootstrap`.
