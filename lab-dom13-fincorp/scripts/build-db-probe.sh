#!/usr/bin/env bash
# Builds the db-probe Lambda bundle into db-probe/dist: the handler, its
# production dependencies (exactly as locked) and the RDS CA bundle.
# Terraform zips db-probe/dist, so run this before `terraform plan/apply`
# in either environment.
#
# The AWS SDK isn't bundled - the nodejs24.x runtime provides it.
#
# Usage: build-db-probe.sh
set -euo pipefail

probe_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../db-probe" && pwd)"
dist="$probe_dir/dist"

rm -rf "$dist"
mkdir -p "$dist"

cp "$probe_dir/src/index.mjs" "$probe_dir/package.json" "$probe_dir/package-lock.json" "$dist/"
npm ci --prefix "$dist" --omit=dev --ignore-scripts --no-audit --no-fund

# One bundle covering every region's RDS certificate authorities.
curl --fail --silent --show-error --location --retry 3 \
  --output "$dist/global-bundle.pem" \
  https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem
grep -q 'BEGIN CERTIFICATE' "$dist/global-bundle.pem"

echo "built $dist ($(du -sh "$dist" | cut -f1))"
