#!/usr/bin/env bash
# Cross-region DR drill for the FinCorp ledger database.
#
#   seed     write deterministic data to the primary DB (us-east-1) and snapshot it
#   backup   on-demand AWS Backup job, then copy the recovery point to the DR vault
#   fail     simulate losing the region: delete the primary DB, no final snapshot,
#            no automated backups left behind                       (RTO clock starts)
#   restore  restore the DB in the DR region from the *copied* recovery point,
#            then give it a new Secrets Manager-managed password there
#   verify   compare the restored data with the seed snapshot         (RTO clock stops)
#   all      every phase above, in order
#   cleanup  delete the restored DR database (it isn't in Terraform state)
#
# Each phase writes its evidence to reports/dr-drill/ and records what the next
# phase needs in reports/dr-drill/state.env, so phases can run one at a time.
#
# AWS credentials come from the environment (e.g. AWS_PROFILE=... dr-drill.sh all).
#
# Usage: dr-drill.sh <seed|backup|fail|restore|verify|all|cleanup>
#
# Variables like failure_at are set by save() or sourced from state.env, and
# JMESPath literals use backticks inside single quotes:
# shellcheck disable=SC2154,SC2016
set -euo pipefail

lab_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="$lab_dir/reports/dr-drill"
state="$out/state.env"
rto_target_seconds=1800

mkdir -p "$out"
touch "$state"
# shellcheck source=/dev/null
source "$state"

log() { printf '%s  %s\n' "$(date -u +%FT%TZ)" "$*" | tee -a "$out/drill.log" >&2; }
now() { date -u +%s; }
save() { echo "$1=$2" >> "$state"; printf -v "$1" '%s' "$2"; }

tf_output() { terraform -chdir="$lab_dir/terraform/environments/$1" output -json "${2:-}"; }

load_config() {
  local primary dr
  primary="$(tf_output primary drill_config)"
  dr="$(terraform -chdir="$lab_dir/terraform/environments/dr" output -json)"

  primary_region=$(jq -r .region <<<"$primary")
  primary_db=$(jq -r .db_instance_identifier <<<"$primary")
  primary_db_arn=$(jq -r .db_instance_arn <<<"$primary")
  db_name=$(jq -r .db_name <<<"$primary")
  primary_probe=$(jq -r .db_probe_function_name <<<"$primary")
  primary_vault=$(jq -r .backup_vault_name <<<"$primary")
  backup_role_arn=$(jq -r .backup_role_arn <<<"$primary")
  retention_days=$(jq -r .backup_retention_days <<<"$primary")

  dr_region=$(jq -r .region.value <<<"$dr")
  dr_vault=$(jq -r .backup_vault_name.value <<<"$dr")
  dr_vault_arn=$(jq -r .backup_vault_arn.value <<<"$dr")
  dr_kms_key_arn=$(jq -r .kms_key_arn.value <<<"$dr")
  restore_role_arn=$(jq -r .restore_role_arn.value <<<"$dr")
  dr_subnet_group=$(jq -r .db_subnet_group_name.value <<<"$dr")
  dr_db_sg=$(jq -r .db_security_group_id.value <<<"$dr")
  dr_param_group=$(jq -r .db_parameter_group_name.value <<<"$dr")
  dr_probe=$(jq -r .db_probe_function_name.value <<<"$dr")
  dr_db="${dr_vault}-ledger"
}

# poll <description> <timeout-seconds> <command...> - the command prints a
# state; stops on a terminal one.
poll() {
  local what="$1" timeout="$2" start status
  shift 2
  start=$(now)
  while true; do
    status="$("$@")"
    case "$status" in
      COMPLETED | available | available/active | deleted) log "$what: $status"; return 0 ;;
      FAILED | ABORTED | EXPIRED | PARTIAL | failed | incompatible-*) log "$what: $status"; return 1 ;;
    esac
    if (($(now) - start > timeout)); then
      log "$what: timed out in state $status"
      return 1
    fi
    sleep 15
  done
}

invoke_probe() {
  local region="$1" fn="$2" payload="$3" dest="$4"
  aws lambda invoke --region "$region" --function-name "$fn" \
    --cli-binary-format raw-in-base64-out --payload "$payload" "$dest" \
    --query FunctionError --output text | grep -qx None || {
    log "probe $fn failed: $(cat "$dest")"
    return 1
  }
  jq . "$dest" >&2
}

phase_seed() {
  log "seed: writing deterministic ledger data to $primary_db ($primary_region)"
  invoke_probe "$primary_region" "$primary_probe" '{"action":"seed"}' "$out/01-seed.json"
}

phase_backup() {
  local job copy rp
  log "backup: on-demand backup of $primary_db into $primary_vault"
  job=$(aws backup start-backup-job --region "$primary_region" \
    --backup-vault-name "$primary_vault" --resource-arn "$primary_db_arn" \
    --iam-role-arn "$backup_role_arn" --lifecycle "DeleteAfterDays=$retention_days" \
    --query BackupJobId --output text)
  save backup_job_id "$job"
  poll "backup job $job" 3600 aws backup describe-backup-job --region "$primary_region" \
    --backup-job-id "$job" --query State --output text
  aws backup describe-backup-job --region "$primary_region" --backup-job-id "$job" > "$out/02-backup-job.json"
  rp=$(jq -r .RecoveryPointArn "$out/02-backup-job.json")
  save primary_recovery_point_arn "$rp"

  log "backup: copying $rp to $dr_vault ($dr_region)"
  copy=$(aws backup start-copy-job --region "$primary_region" \
    --recovery-point-arn "$rp" --source-backup-vault-name "$primary_vault" \
    --destination-backup-vault-arn "$dr_vault_arn" --iam-role-arn "$backup_role_arn" \
    --lifecycle "DeleteAfterDays=$retention_days" --query CopyJobId --output text)
  save copy_job_id "$copy"
  poll "copy job $copy" 3600 aws backup describe-copy-job --region "$primary_region" \
    --copy-job-id "$copy" --query CopyJob.State --output text
  aws backup describe-copy-job --region "$primary_region" --copy-job-id "$copy" > "$out/03-copy-job.json"
  save dr_recovery_point_arn "$(jq -r .CopyJob.DestinationRecoveryPointArn "$out/03-copy-job.json")"
  aws backup describe-recovery-point --region "$dr_region" \
    --backup-vault-name "$dr_vault" --recovery-point-arn "$dr_recovery_point_arn" > "$out/04-dr-recovery-point.json"
  log "backup: DR recovery point $dr_recovery_point_arn"
}

phase_fail() {
  log "fail: simulating loss of $primary_region - deleting $primary_db"
  aws rds modify-db-instance --region "$primary_region" --db-instance-identifier "$primary_db" \
    --no-deletion-protection --apply-immediately --query DBInstance.DeletionProtection > /dev/null
  save failure_at "$(now)"
  log "fail: RTO clock started"
  aws rds delete-db-instance --region "$primary_region" --db-instance-identifier "$primary_db" \
    --skip-final-snapshot --delete-automated-backups > "$out/05-delete-primary.json"
  aws rds wait db-instance-deleted --region "$primary_region" --db-instance-identifier "$primary_db"
  log "fail: $primary_db deleted"
  {
    echo "## RDS instances in $primary_region after the failure"
    aws rds describe-db-instances --region "$primary_region" --query 'DBInstances[].DBInstanceIdentifier' --output json
    echo "## RDS automated backups in $primary_region for $primary_db"
    aws rds describe-db-instance-automated-backups --region "$primary_region" \
      --query "DBInstanceAutomatedBackups[?DBInstanceIdentifier=='$primary_db']" --output json
  } > "$out/06-primary-after-failure.txt"
}

phase_restore() {
  local metadata job db_arn
  log "restore: restoring $dr_db in $dr_region from $dr_recovery_point_arn"

  # Start from what AWS Backup inferred, then point it at the DR landing zone.
  metadata=$(aws backup get-recovery-point-restore-metadata --region "$dr_region" \
    --backup-vault-name "$dr_vault" --recovery-point-arn "$dr_recovery_point_arn" \
    --query RestoreMetadata --output json |
    jq -c --arg id "$dr_db" --arg subnets "$dr_subnet_group" --arg sg "$dr_db_sg" --arg pg "$dr_param_group" '
      . + {
        DBInstanceIdentifier: $id,
        DBSubnetGroupName: $subnets,
        VpcSecurityGroupIds: ([$sg] | tojson),
        DBParameterGroupName: $pg,
        MultiAZ: "false",
        PubliclyAccessible: "false",
        DeletionProtection: "false"
      }
      # The source comes from the recovery point ARN, not the metadata (the
      # copy still names the primary-region snapshot). InformationalOnly:* keys
      # and gp3 baseline IOPS/port 0 are read-only values, not restore inputs.
      # DBName must be null for a PostgreSQL snapshot restore (the database is
      # in the snapshot); t4g classes take no ProcessorFeatures.
      | del(.AvailabilityZone, .DBSnapshotIdentifier, .IOPS, .Port, ."aws:backup:request-id",
            .DBName, .ProcessorFeatures)
      | with_entries(select(.key | startswith("InformationalOnly:") | not))')
  jq . <<<"$metadata" > "$out/07-restore-metadata.json"

  job=$(aws backup start-restore-job --region "$dr_region" \
    --recovery-point-arn "$dr_recovery_point_arn" --iam-role-arn "$restore_role_arn" \
    --metadata "$metadata" --resource-type RDS --query RestoreJobId --output text)
  save restore_job_id "$job"
  poll "restore job $job" 3600 aws backup describe-restore-job --region "$dr_region" \
    --restore-job-id "$job" --query Status --output text
  aws backup describe-restore-job --region "$dr_region" --restore-job-id "$job" > "$out/08-restore-job.json"
  db_arn=$(jq -r .CreatedResourceArn "$out/08-restore-job.json")
  save dr_db_arn "$db_arn"
  aws rds wait db-instance-available --region "$dr_region" --db-instance-identifier "$dr_db"

  # The primary's password secret lived in the lost region. Rotate the master
  # password into a new RDS-managed secret in the DR region, under its key.
  log "restore: moving the master password to a Secrets Manager secret in $dr_region"
  aws rds modify-db-instance --region "$dr_region" --db-instance-identifier "$dr_db" \
    --manage-master-user-password --master-user-secret-kms-key-id "$dr_kms_key_arn" \
    --apply-immediately > /dev/null
  poll "DR master user secret" 900 aws rds describe-db-instances --region "$dr_region" \
    --db-instance-identifier "$dr_db" \
    --query 'join(`/`, [DBInstances[0].DBInstanceStatus, DBInstances[0].MasterUserSecret.SecretStatus || `none`])' \
    --output text
  aws rds describe-db-instances --region "$dr_region" --db-instance-identifier "$dr_db" \
    --query 'DBInstances[0]' > "$out/09-dr-instance.json"
  save dr_db_host "$(jq -r .Endpoint.Address "$out/09-dr-instance.json")"
  save dr_db_secret_arn "$(jq -r .MasterUserSecret.SecretArn "$out/09-dr-instance.json")"
  log "restore: $dr_db available at $dr_db_host"
}

phase_verify() {
  local payload recovered_at rto ok
  log "verify: checking $dr_db against the seed snapshot"
  payload=$(jq -nc --arg host "$dr_db_host" --arg secret "$dr_db_secret_arn" --arg db "$db_name" \
    '{action: "verify", host: $host, secretArn: $secret, database: $db}')
  invoke_probe "$dr_region" "$dr_probe" "$payload" "$out/10-verify.json"
  recovered_at=$(now)

  ok=$(jq -n --slurpfile a "$out/01-seed.json" --slurpfile b "$out/10-verify.json" '
    [ "accounts", "transactions", "amount_total", "transactions_md5", "seeded_at" ]
    | all(. as $k | $a[0][$k] == $b[0][$k])')
  rto=$((recovered_at - failure_at))

  {
    echo "# DR drill summary"
    echo
    echo "| | |"
    echo "|---|---|"
    echo "| Primary | \`$primary_db\` ($primary_region) - deleted |"
    echo "| Restored | \`$dr_db\` ($dr_region) from \`$dr_recovery_point_arn\` |"
    echo "| Failure (primary deleted) | $(date -u -d "@$failure_at" +%FT%TZ) |"
    echo "| Recovered (restored + verified) | $(date -u -d "@$recovered_at" +%FT%TZ) |"
    echo "| **RTO** | **$((rto / 60)) min $((rto % 60)) s** (target $((rto_target_seconds / 60)) min) |"
    echo "| Data matches the seed | $ok |"
    echo
    echo "| Check | Seed (primary) | Restored (DR) |"
    echo "|---|---|---|"
    for k in accounts transactions amount_total transactions_md5 seeded_at server_version tls; do
      echo "| $k | $(jq -r ".$k" "$out/01-seed.json") | $(jq -r ".$k" "$out/10-verify.json") |"
    done
  } > "$out/summary.md"
  cat "$out/summary.md" >&2

  [[ "$ok" == true ]] || { log "verify: restored data does NOT match the seed"; return 1; }
  ((rto <= rto_target_seconds)) || { log "verify: RTO ${rto}s exceeds the ${rto_target_seconds}s target"; return 1; }
  log "verify: data matches, RTO ${rto}s within target"
}

phase_cleanup() {
  log "cleanup: deleting restored $dr_db in $dr_region"
  aws rds delete-db-instance --region "$dr_region" --db-instance-identifier "$dr_db" \
    --skip-final-snapshot --delete-automated-backups > /dev/null
  aws rds wait db-instance-deleted --region "$dr_region" --db-instance-identifier "$dr_db"
  log "cleanup: $dr_db deleted"
}

case "${1:-}" in
  seed | backup | fail | restore | verify | cleanup)
    load_config
    "phase_$1"
    ;;
  all)
    load_config
    : > "$state"
    for p in seed backup fail restore verify; do "phase_$p"; done
    ;;
  *)
    echo "usage: $0 <seed|backup|fail|restore|verify|all|cleanup>" >&2
    exit 2
    ;;
esac
