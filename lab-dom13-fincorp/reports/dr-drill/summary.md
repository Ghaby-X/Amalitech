# DR drill summary

| | |
|---|---|
| Primary | `lab-dom13-sandbox-ledger` (us-east-1) - deleted |
| Restored | `lab-dom13-sandbox-dr-ledger` (eu-west-1) from `arn:aws:rds:eu-west-1:448049788660:snapshot:awsbackup:copyjob-9fea7830-9bfe-4685-b528-43bdb86b0696` |
| Failure (primary deleted) | 2026-11-30T06:53:21Z |
| Recovered (restored + verified) | 2026-11-30T07:13:36Z |
| **RTO** | **20 min 15 s** (target 30 min) |
| Data matches the seed | true |

| Check | Seed (primary) | Restored (DR) |
|---|---|---|
| accounts | 3 | 3 |
| transactions | 10000 | 10000 |
| amount_total | -1050.00 | -1050.00 |
| transactions_md5 | be04e081500976a24d2d6d8f0f536dfc | be04e081500976a24d2d6d8f0f536dfc |
| seeded_at | 2026-11-29T21:26:07.621Z | 2026-11-29T21:26:07.621Z |
| server_version | 18.3 | 18.3 |
| tls | true | true |
