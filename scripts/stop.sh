#!/usr/bin/env bash
# Emergency stop: takes an environment offline so that it stops costing money. Nothing is
# deleted. `make apply STACK=<env>` puts both settings back.
set -euo pipefail
cd "$(dirname "$0")"

env=$1

# First, because it works at once. 0 means that AWS starts no copy, whoever calls.
./aws.sh lambda put-function-concurrency --function-name "sangh-$env-api" --reserved-concurrent-executions 0 >/dev/null
echo "The API is stopped."

# CloudFront also charges for requests that fail, so close it too.
id=$(./aws.sh cloudfront list-distributions --output json |
  jq -r --arg comment "sangh-$env API" '.DistributionList.Items[]? | select(.Comment == $comment) | .Id')
if [[ -z $id ]]; then
  echo "CloudFront has no distribution for $env." >&2
  exit 1
fi
current=$(./aws.sh cloudfront get-distribution-config --id "$id" --output json)
jq --arg id "$id" '{Id: $id, IfMatch: .ETag, DistributionConfig: (.DistributionConfig | .Enabled = false)}' <<<"$current" |
  ./aws.sh --json-input cloudfront update-distribution >/dev/null
echo "CloudFront is closing; this takes a few minutes. To undo: make apply STACK=$env"
