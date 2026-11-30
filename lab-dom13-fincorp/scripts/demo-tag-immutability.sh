#!/usr/bin/env bash
# Shows that an ECR tag can't be repointed: builds a throwaway image that
# differs from the one already pushed under <tag>, tries to push it under the
# same tag, and expects ECR to reject it with ImageTagAlreadyExistsException.
# The original image is untouched. Output goes to
# reports/immutability/<tag>.txt.
#
# AWS credentials come from the environment.
#
# Usage: demo-tag-immutability.sh <ecr-repository-url> <existing-tag>
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <ecr-repository-url> <existing-tag>" >&2
  exit 2
fi

repo_url="$1" tag="$2"
repo="${repo_url#*/}"
region="$(cut -d. -f4 <<<"$repo_url")"
lab_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="$lab_dir/reports/immutability"
mkdir -p "$out"

{
  echo "# Tag immutability check - $(date -u +%FT%TZ)"
  echo
  echo "## Repository settings"
  aws ecr describe-repositories --region "$region" --repository-names "$repo" \
    --query 'repositories[0].{imageTagMutability:imageTagMutability,scanOnPush:imageScanningConfiguration.scanOnPush}'
  echo
  echo "## Image currently tagged $tag"
  aws ecr describe-images --region "$region" --repository-name "$repo" --image-ids imageTag="$tag" \
    --query 'imageDetails[0].{digest:imageDigest,tags:imageTags,pushedAt:imagePushedAt}'
} | tee "$out/$tag.txt"

aws ecr get-login-password --region "$region" |
  docker login --username AWS --password-stdin "${repo_url%%/*}" > /dev/null 2>&1

# A different image: a tiny one with a unique label, so its digest can't
# match the existing image.
ctx="$(mktemp -d)"
# Remove the temp context and the stored ECR login on exit.
trap 'rm -rf "$ctx"; docker logout "${repo_url%%/*}" > /dev/null 2>&1 || true' EXIT
printf 'FROM scratch\nLABEL demo=tag-immutability-%s\nCOPY Dockerfile /\n' "$(date +%s)" > "$ctx/Dockerfile"
docker build --quiet --tag "$repo_url:$tag" "$ctx" > /dev/null

{
  echo
  echo "## Pushing a different image under $tag"
  if docker push --quiet "$repo_url:$tag" 2>&1; then
    echo "UNEXPECTED: push succeeded - the tag is mutable"
    exit 1
  fi
  echo
  echo "## Image still tagged $tag (unchanged)"
  aws ecr describe-images --region "$region" --repository-name "$repo" --image-ids imageTag="$tag" \
    --query 'imageDetails[0].{digest:imageDigest,tags:imageTags,pushedAt:imagePushedAt}'
} 2>&1 | tee -a "$out/$tag.txt"

# Don't leave the throwaway image pointing at the real tag locally.
docker rmi "$repo_url:$tag" > /dev/null
