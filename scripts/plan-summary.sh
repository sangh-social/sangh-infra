#!/usr/bin/env bash
# Plans a folder in CI and prints only which resources change. This repository is public
# and so are its logs, while a full plan shows the domain, the account id and more.
#
#   plan-summary.sh <folder>
set -euo pipefail
cd "$(dirname "$0")/.."

dir=$1
private=$(mktemp -d)
trap 'rm -rf "$private" "$dir/ci.tfplan"' EXIT

terraform() {
  docker run --rm --user "$(id -u):$(id -g)" -v "$PWD:/src" -w /src \
    -e AWS_REGION -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_SESSION_TOKEN \
    -e TF_VAR_domain -e TF_VAR_alert_email \
    "hashicorp/terraform:$(awk '/^TERRAFORM_VERSION/ {print $3}' Makefile)" -chdir="$dir" "$@"
}

echo "**$dir**"
echo

# No lock: the plan role cannot write to the state bucket.
if ! {
  terraform init -input=false -lockfile=readonly -backend-config="bucket=$STATE_BUCKET" &&
    terraform plan -input=false -lock=false -out=ci.tfplan &&
    terraform show -json ci.tfplan >"$private/plan.json"
} >"$private/log" 2>&1; then
  echo "The plan failed. The error may hold private values, so it is not shown: run \`make plan\` on your computer."
  exit 1
fi

jq -r '
  [.resource_changes[]?
    | select(.change.actions != ["no-op"] and .change.actions != ["read"])
    | "- \(.change.actions | if length == 2 then "**replace**" elif . == ["delete"] then "**delete**" else .[0] end) `\(.address)`"]
  | if length == 0 then "No changes." else .[] end
' "$private/plan.json"
