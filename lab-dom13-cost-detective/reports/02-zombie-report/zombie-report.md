# Zombie asset report - eu-north-1

Scanned 2026-11-30T09:28:53+00:00. Idle = average CPU below 5.0% over 1 h.

| Type | Resource | Name | Detail | Est. $/month |
|---|---|---|---|---|
| Unattached EBS volume | `vol-0dd9fe2cfc51d831c` | zombie-data-scratch | 20 GiB gp3, unattached, 0 d old | 1.67 |
| Unattached EBS volume | `vol-0a6d2fdb94d8de7c3` | zombie-data-old-app | 50 GiB gp3, unattached, 0 d old | 4.18 |
| Unattached EBS volume | `vol-0cc81d71e0a0f644e` | zombie-data-legal-hold | 10 GiB gp3, unattached, 0 d old | 0.84 |
| Unassociated Elastic IP | `eipalloc-08d5266dd04707610` | zombie-eip-old-nat | 13.48.69.208, not associated | 3.65 |
| Unassociated Elastic IP | `eipalloc-05977dddc48abf294` | zombie-eip-old-bastion | 16.16.176.116, not associated | 3.65 |
| Idle EC2 instance | `i-037187deae8d240ca` | zombie-idle-report-server | m7i.large, avg CPU 0.34% over 1 h | 78.18 |

**Estimated waste: $92.17/month**
