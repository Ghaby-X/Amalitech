#!/usr/bin/env bash
# Copies the primary environment's `pipeline_config` output into GitHub
# repository variables (DOM13_*), which the workflow reads. Repository-level,
# not environment-level, because PR builds run outside any environment.
# None of these values is secret.
#
# AWS credentials come from the environment (Terraform reads the state).
#
# Usage: sync-github-vars.sh [owner/repo]
set -euo pipefail

repo="${1:-Ghaby-X/Amalitech}"
lab_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

config="$(terraform -chdir="$lab_dir/terraform/environments/primary" output -json pipeline_config)"

while IFS=$'\t' read -r name value; do
  gh variable set "$name" --repo "$repo" --body "$value"
  echo "set $name"
done < <(jq -r 'to_entries[] | [.key, .value] | @tsv' <<<"$config")
