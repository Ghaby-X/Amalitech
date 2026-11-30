# Lab DOM13 - FinCorp: Immutable and Indestructible Pipeline

This lab builds a FinCorp ledger API with a GitHub Actions pipeline that pulls
every npm package through AWS CodeArtifact. The pipeline scans the image with
Trivy before pushing it to ECR, and checks the ECR scan after the push. Either
check fails the build on a HIGH or CRITICAL vulnerability. ECR tags are
immutable, so a published tag can never be overwritten.

The ledger's PostgreSQL database runs on RDS in us-east-1. AWS Backup backs it
up daily and copies each backup to a locked vault in eu-west-1. A drill deleted
the primary database and restored it in eu-west-1 from the copy, with the data
verified, in 20 minutes 15 seconds against a 30-minute target. The DR region is
eu-west-1 rather than us-west-2 because an organization policy blocks us-west-2
in this account.

![Architecture](architecture.png)

## Contents

| Path | Purpose |
|---|---|
| [`app/`](app) | Ledger API (Express 5, Node.js 24), tests, hardened `Dockerfile` |
| [`db-probe/`](db-probe) | In-VPC Lambda that seeds the database and verifies it after a restore |
| [`scripts/`](scripts) | DR drill, tag immutability demo, helpers |
| [`terraform/`](terraform) | `bootstrap/`, `environments/primary` (us-east-1), `environments/dr` (eu-west-1), `modules/` |
| [`../.github/workflows/lab-dom13-fincorp-pipeline.yml`](../.github/workflows/lab-dom13-fincorp-pipeline.yml) | The pipeline |
| [`reports/`](reports), [`screenshots/`](screenshots) | Evidence |

## Artifact pipeline

```
PR / push to main
 ├─ test ...... OIDC → CodeArtifact token → npm ci → npm test
 ├─ image ..... docker build → Trivy gate (HIGH/CRITICAL) → Syft SBOM
 └─ publish ... main only: push <sha>-<run>-<attempt> → ECR scan gate (HIGH/CRITICAL)
```

- **CodeArtifact:**
  - `fincorp-npm` is the only registry the pipeline uses. Its upstream is
    `npm-public-proxy`, which connects to `public:npmjs`.
  - Cached packages are set to *publish: block*, which protects against
    dependency confusion.
  - Tokens last 15 minutes. Inside `docker build`, the `.npmrc` is a BuildKit
    secret, so it never ends up in an image layer.
- **ECR:**
  - `IMMUTABLE` tags, scan on push, KMS encryption.
  - The image pushed is the exact image Trivy scanned.
- **Hardening:**
  - Actions are pinned to commit SHAs, and scanner downloads are checked by
    SHA-256.
  - `permissions: {}` at the workflow level.
  - No stored AWS keys. Two OIDC roles: **build** (CodeArtifact read) and
    **publish** (ECR push), and publish is trusted only in the `fincorp`
    environment (main).

### Demo: vulnerable dependency

| Run | Change | Result | Evidence |
|---|---|---|---|
| [46375352678](https://github.com/Ghaby-X/Amalitech/actions/runs/46375352678) | Baseline | Pushed `f641b1c-6-1`, 0 findings | [`01-baseline-publish`](reports/01-baseline-publish) |
| [46375796550](https://github.com/Ghaby-X/Amalitech/actions/runs/46375796550) (PR #16) | Add `lodash@4.17.20` | **Blocked**: 2 HIGH (CVE-2021-23337, CVE-2026-4800). Nothing pushed | [`02-blocked-vuln-dep`](reports/02-blocked-vuln-dep) |
| [46376252993](https://github.com/Ghaby-X/Amalitech/actions/runs/46376252993) | Upgrade to `lodash@4.18.1` | Pushed `438844f-9-1`, 0 findings | [`03-fixed-publish`](reports/03-fixed-publish) |

### Demo: tag immutability

[`scripts/demo-tag-immutability.sh`](scripts/demo-tag-immutability.sh) pushes a
different image under an existing tag. ECR rejects it, and the original digest
is unchanged ([report](reports/immutability/f641b1c-6-1.txt)):

```
The image tag 'f641b1c-6-1' already exists in the 'fincorp/ledger' repository
and cannot be overwritten because the tag is immutable.
```

## Disaster recovery

- **Primary (us-east-1):**
  - RDS PostgreSQL 18 in private subnets.
  - Storage encrypted with a customer-managed KMS key.
  - The password is managed by RDS in Secrets Manager, and TLS is enforced.
- **Backup plan:**
  - Daily at 05:00 UTC, kept 7 days.
  - Selects the database by tag.
  - Copies each recovery point to eu-west-1, re-encrypted with the DR key.
- **DR (eu-west-1):**
  - The vault has **Vault Lock** in governance mode, with retention between
    7 and 35 days.
  - The VPC, subnet group, security groups and parameter group are already in
    place (pilot light), so the restore builds nothing.
  - The Terraform state bucket also lives here.

### Drill ([`scripts/dr-drill.sh`](scripts/dr-drill.sh))

1. **seed:** write 10,000 deterministic rows.
2. **backup:** take a backup and copy it to eu-west-1.
3. **fail:** delete the primary.
4. **restore:** restore in eu-west-1 from the copied backup.
5. **verify:** compare the data with the seed.

| | Seed (us-east-1) | Restored (eu-west-1) |
|---|---|---|
| accounts / transactions | 3 / 10000 | 3 / 10000 |
| amount_total | -1050.00 | -1050.00 |
| transactions_md5 | `be04e081…0f536dfc` | `be04e081…0f536dfc` |
| **RTO** | primary deleted 06:53:21 UTC | verified 07:13:36 UTC: **20 min 15 s** |

Evidence: [`reports/dr-drill`](reports/dr-drill).

## Screenshots

| | |
|---|---|
| CodeArtifact repository with its upstream and cached packages | ![](screenshots/08-codeartifact-fincorp-npm-cached-packages.jpg) |
| ECR: immutable tags, scan on push | ![](screenshots/11-ecr-immutable-scan-on-push.jpg) |
| Vulnerable dependency blocked, publish skipped | ![](screenshots/10-blocked-vuln-dep-publish-skipped.jpg) |
| Fixed: all jobs pass on `main` | ![](screenshots/12-fixed-publish-passed.jpg) |
| DR vault: governance lock, copied recovery points | ![](screenshots/02-dr-vault-locked-recovery-points.jpg) |
| Copy job, us-east-1 → eu-west-1 | ![](screenshots/04-copy-job-us-east-1-to-eu-west-1.jpg) |
| Region failure: primary deleting | ![](screenshots/05-primary-deleting-region-failure.jpg) |
| Restored database in eu-west-1 | ![](screenshots/07-dr-restored-db-available-eu-west-1.jpg) |

## Running it

AWS credentials come from the environment (e.g. `AWS_PROFILE=...` on the command line).

```bash
terraform -chdir=terraform/bootstrap init && terraform -chdir=terraform/bootstrap apply
scripts/build-db-probe.sh
for env in dr primary; do                     # DR first: primary reads its vault ARN
  terraform -chdir=terraform/environments/$env init && terraform -chdir=terraform/environments/$env apply
done
scripts/sync-github-vars.sh Ghaby-X/Amalitech  # pipeline variables
scripts/dr-drill.sh all                        # seed → backup → fail → restore → verify
```

Create a `fincorp` GitHub environment restricted to `main`.

Teardown: `scripts/dr-drill.sh cleanup`, then `terraform destroy` in `primary`,
`dr` and `bootstrap`.
