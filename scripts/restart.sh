#!/usr/bin/env bash
# Starts fresh copies of both functions with the same code. They read their secrets only
# at start, and `live` points at a fixed version, so neither a new secret nor a setting
# changed by Terraform works before this (or a deploy).
set -euo pipefail
cd "$(dirname "$0")"

env=$1

for part in worker api; do
  function="sangh-$env-$part"
  # AWS makes a new version only if something changed, so change the description.
  ./aws.sh lambda update-function-configuration --function-name "$function" \
    --description "Restarted $(date -u +%Y-%m-%dT%H:%M:%SZ)" >/dev/null
  ./aws.sh lambda wait function-updated-v2 --function-name "$function"
  version=$(./aws.sh lambda publish-version --function-name "$function" --query Version --output text)
  ./aws.sh lambda wait published-version-active --function-name "$function" --qualifier "$version"
  ./aws.sh lambda update-alias --function-name "$function" --name live --function-version "$version" >/dev/null
  echo "$function: version $version is live"
done
