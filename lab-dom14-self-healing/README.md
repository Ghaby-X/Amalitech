# Lab DOM14 - The "Self-Healing" System (TechStream)

This lab runs TechStream's deliberately buggy web server behind a load
balancer and watches it with the four Golden Signals in CloudWatch. When a
chaos script makes the server fail, an alarm fires and an EventBridge rule runs
a Lambda that fixes it: a rolling restart through SSM Run Command, plus a
scale-out when the CPU is saturated. Across three injected incidents the system
detected each fault within about five minutes and healed itself within about
ten seconds, so no engineer was paged. Each error-rate alarm also opened an
AI-assisted CloudWatch investigation to analyse the root cause.

The brief asks for Amazon DevOps Guru. DevOps Guru stopped accepting new
customers on 29 October 2026, and this account had never used it, so enabling
it is refused ([evidence](reports/00-devops-guru/onboarding-refused.txt)). AWS
recommends **CloudWatch investigations** as the replacement, and that is what
the lab uses.

![Architecture](architecture.png)

## Contents

| Path | Purpose |
|---|---|
| [`app/techstream_web.py`](app/techstream_web.py) | The buggy web server: Python standard library, with chaos switches that only answer on localhost |
| [`lambdas/`](lambdas) | `remediation.py` (the self-healing action) and `load_generator.py` (steady traffic) |
| [`scripts/`](scripts) | `chaos.sh`, `incident-report.sh`, `render-signals.sh` |
| [`terraform/`](terraform) | `bootstrap/`, `environments/sandbox/`, `modules/` - eu-west-1 |
| [`reports/`](reports) | Setup, baseline and one folder per incident |

## 1. Monitoring stack - Golden Signals

The app runs as a systemd service on an Auto Scaling group of two `t4g.small`
instances. They sit in private subnets with no NAT gateway, and reach SSM,
CloudWatch Logs and CloudWatch through VPC interface endpoints. A Lambda sends
about 5 requests a second so the signals always have data.

| Signal | Metric | Detection |
|---|---|---|
| **Latency** | ALB `TargetResponseTime` p50/p90/p99 | ML **anomaly detection** band on p90, with an alarm |
| **Traffic** | ALB `RequestCount` | ML anomaly detection band |
| **Errors** | target 5xx count and **error rate** = 5xx / requests | Alarm at **> 5%** |
| **Saturation** | CPU, memory (CloudWatch agent), active connections, instances in service | Alarm at CPU > 80% |

All of it is on the `techstream-golden-signals` CloudWatch dashboard. The
graphs in this README come from the same metrics, rendered with
`GetMetricWidgetImage`.

The load balancer's health check (`/health`) stays green while the app is
failing. That is deliberate: only the error-rate signal catches this kind of
fault.

| Baseline: errors | Baseline: latency |
|---|---|
| ![](reports/02-baseline/3-errors.png) | ![](reports/02-baseline/1-latency.png) |

## 2. Anomaly injection - [`chaos.sh`](scripts/chaos.sh)

`chaos.sh errors 0.5 | cpu 2 | latency 800 | reset` uses SSM Run Command to call
the app's local chaos switches. The faults live in the server process's memory,
so restarting the service clears them.

## 3. Alerting and remediation

```
error-rate > 5% (2 min)  ─┐
cpu > 80% (3 min)        ─┴─> EventBridge "CloudWatch Alarm State Change" = ALARM
                               └─> remediation Lambda
                                     ├─ SSM rolling restart (one instance at a time)
                                     └─ CPU alarm: scale the ASG out +1
error rate still > 5% after 10 min ──> SNS email: page an engineer
```

The remediation Lambda's IAM policy only allows `ssm:SendCommand` on instances
tagged `Service=techstream-web`, and scale-out only on this Auto Scaling group.

### Incidents

| # | Chaos | Detected | Self-healing action | Recovered | Engineer paged? |
|---|---|---|---|---|---|
| 1 | 50% HTTP 500 | 19:40:59 (+4 min) | Rolling restart of 2 instances, **10.5 s** | 19:44:59 | No |
| 2 | CPU burn on both vCPUs | 20:26:27 (+4.5 min) | Restart + **scale-out 2 → 3**, **10.6 s** | 20:28:27 | No |
| 3 | 50% HTTP 500 again | 20:37:59 (+5 min) | Rolling restart of 3 instances, **10.5 s** | 20:41:59 | No |

Detection time is the alarm's evaluation window plus CloudWatch's metric
delay. Each incident has its own folder with the timeline, alarm history,
remediation log, SSM output and graphs:
[1](reports/03-incident-1-errors), [2](reports/04-incident-2-cpu),
[3](reports/05-incident-3-errors-again).

| Incident 1: error rate to 50%, then 0 after the restart | Incident 2: CPU to 100%, restart and a third instance |
|---|---|
| ![](reports/03-incident-1-errors/3-errors.png) | ![](reports/04-incident-2-cpu/4-saturation.png) |

## 4. AI analysis - CloudWatch investigations

The error-rate, CPU and latency-anomaly alarms each have the investigation
group as an alarm action. Each alarm opened an investigation with the AI
assistant attached (`attachAssistant: true`). The assistant correlates the
alarm with related metrics, logs and recent changes, and suggests root-cause
hypotheses.

| Alarm | Investigation |
|---|---|
| Incident 1 - error rate | `oh4Mp2rN9ecpCDTs`, new |
| Incident 2 - CPU saturation | `uMU9CIaX1BQOqraj`, new |
| Incident 3 - error rate again | Added to `oh4Mp2rN9ecpCDTs` (`isDuplicate: true`): CloudWatch groups repeats of the same alarm |

CloudTrail records:
[`reports/06-investigations`](reports/06-investigations/create-investigation-cloudtrail.json).
The investigation group is created through CloudFormation
(`AWS::AIOps::InvestigationGroup`), because the Terraform AWS provider has no
resource for it. Investigation findings have no public read API, so the export
is the console screenshots below.

**What the AI concluded:**
- **Error-rate investigation:** its top hypothesis is *"Chaos Engineering
  Test Triggered Automated Remediation"*. It names the 50% HTTP 500 injection
  on `/api/orders`, the two instances and the alarm breach, and says the
  remediation Lambda's restart resolved it - the actual root cause. Its key
  findings tie the ALB 5xx spike (394 errors, 2xx falling from 1250 to 856)
  to target-group and Auto Scaling changes.
- **CPU investigation** (the CPU alarm opened its own): it correlated the spike
  to 99.67% with a new `cpu_workers` chaos pattern in the access logs, which is
  correct. It also weighted the instance refresh that happened shortly before,
  a plausible but secondary correlation. That is a fair reminder that AI
  hypotheses still need a human check.

| | |
|---|---|
| Error rate: overview and top hypothesis | ![](screenshots/investigation-error-rate-hypothesis.png) |
| Error rate: key findings | ![](screenshots/investigation-error-rate-key-findings.png) |
| CPU saturation: key findings and log pattern | ![](screenshots/investigation-cpu-key-findings.png) |
| CPU saturation: degradation and correlated changes | ![](screenshots/investigation-cpu-degradation-and-changes.png) |

## Running it

AWS credentials and the alert email come from the environment, never the code.

```bash
export AWS_PROFILE=...  TF_VAR_alert_email=...
terraform -chdir=terraform/bootstrap init && terraform -chdir=terraform/bootstrap apply
terraform -chdir=terraform/environments/sandbox init && terraform -chdir=terraform/environments/sandbox apply
# confirm the SNS email, let traffic build a baseline, then:
scripts/chaos.sh errors 0.5                                  # watch the dashboard heal itself
scripts/incident-report.sh reports/my-incident <start-time>
```

Teardown: `terraform destroy` in `environments/sandbox`, then in `bootstrap`.
An investigation group with open investigations can't be deleted, and
CloudFormation's stack delete left it behind. To remove it, end the
investigations in the console (CloudWatch → AI Operations → Investigations),
then run `aws aiops delete-investigation-group --identifier <arn>`.
