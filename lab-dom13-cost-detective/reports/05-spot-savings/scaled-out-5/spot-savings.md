# Spot savings - lab-dom13-cost-web (eu-north-1)

Checked 2026-11-30T09:34:23+00:00. On-Demand base: 1, On-Demand above base: 0%, Spot strategy: `price-capacity-optimized`.

| Instance | Type | AZ | Purchase option | On-Demand $/h | Paid $/h |
|---|---|---|---|---|---|
| `i-07d10570f3a7f3212` | m7g.medium | eu-north-1c | spot | 0.0434 | 0.0076 |
| `i-078ac5607ddf9ee2e` | c7g.medium | eu-north-1a | spot | 0.0387 | 0.0099 |
| `i-0888e4b04c465c4f4` | t4g.small | eu-north-1a | on-demand | 0.0172 | 0.0172 |
| `i-011001bb121f445ff` | t4g.small | eu-north-1b | spot | 0.0172 | 0.0041 |
| `i-031e8f9d027ff6fd0` | t4g.small | eu-north-1b | spot | 0.0172 | 0.0041 |

| | Hourly | Monthly (730 h) |
|---|---|---|
| All On-Demand | $0.1337 | $97.60 |
| Mixed (this ASG) | $0.0429 | $31.32 |
| **Saving** | | **67.9%** |
