#!/usr/bin/env bash
# Writes secrets to SSM Parameter Store, so they never pass through Terraform or its
# state (topic 1). Values are never printed, and are passed through pipes because
# other programs on this computer can read command lines.
#
#   secrets.sh fill <env>            create what is missing; safe to run again
#   secrets.sh set <env> <name>      replace one value
#   secrets.sh rotate-origin <env>   change ORIGIN_SECRET without downtime
set -euo pipefail
cd "$(dirname "$0")"

# The functions read everything under $app at start. The migrator's login can change the
# schema, so it is kept where they cannot read it.
app="/sangh/$2"
deploy="/sangh-deploy/$2"

# Without an input of its own, a call would swallow what you paste into the prompts below.
aws() { ./aws.sh "$@" </dev/null; }

path_of() {
  case $1 in
    MIGRATOR_DATABASE_URL) echo "$deploy/$1" ;;
    *) echo "$app/$1" ;;
  esac
}

# put NAME VALUE
put() {
  path=$(path_of "$1") value=$2 jq -n '{Name: env.path, Value: env.value, Type: "SecureString", Overwrite: true}' |
    ./aws.sh --json-input ssm put-parameter >/dev/null
  echo "saved $(path_of "$1")"
}

get() {
  aws ssm get-parameter --name "$(path_of "$1")" --with-decryption --query Parameter.Value --output text
}

# The names that exist. A failure here stops the script: taking it for "none" would
# replace every secret.
load_names() {
  names=$(for path in "$app" "$deploy"; do
    aws ssm get-parameters-by-path --path "$path" --query 'Parameters[].Name' --output json
  done | jq -r '.[]')
}

exists() { grep -qxF "$(path_of "$1")" <<<"$names"; }

check() {
  local name=$1 value=$2
  case $name in
    DATABASE_URL | MIGRATOR_DATABASE_URL)
      [[ $value =~ ^postgres(ql)?://[^@]+@[^/]+/.+ ]] || { echo "$name is not a postgres:// address" >&2; return 1; }
      [[ $value =~ [?\&]sslmode=verify-full(\&|$) ]] || { echo "$name needs sslmode=verify-full" >&2; return 1; }
      ;;&
    DATABASE_URL)
      [[ $value == *://sangh_app:* ]] || { echo "$name must sign in as sangh_app" >&2; return 1; }
      [[ $value == *-pooler.* ]] || { echo "$name must be Neon's pooled address, with -pooler in it" >&2; return 1; }
      ;;
    MIGRATOR_DATABASE_URL)
      [[ $value == *://sangh_migrator:* ]] || { echo "$name must sign in as sangh_migrator" >&2; return 1; }
      [[ $value != *-pooler.* ]] || { echo "$name must be Neon's direct address, without -pooler" >&2; return 1; }
      ;;
    JWT_KEY | JWT_KEY_PREVIOUS)
      [[ $(base64 -d <<<"$value" 2>/dev/null | wc -c) -ge 32 ]] || { echo "$name needs 32 bytes in base64" >&2; return 1; }
      ;;
    ORIGIN_SECRET | ORIGIN_SECRET_PREVIOUS | INTERNAL_SECRET)
      [[ ${#value} -ge 32 ]] || { echo "$name needs at least 32 characters" >&2; return 1; }
      ;;
    REVIEW_ACCOUNT_CODE)
      [[ $value =~ ^[0-9]{6}$ ]] || { echo "$name is not 6 digits" >&2; return 1; }
      ;;
    *)
      echo "unknown secret: $name" >&2
      return 1
      ;;
  esac
}

ask() {
  local value
  read -rsp "$1 (not shown while you paste): " value
  echo
  check "$1" "$value"
  put "$1" "$value"
}

# CloudFront adds ORIGIN_SECRET to every request, so it needs a copy.
copy_origin_secret() {
  local arn etag secret
  arn=$(aws cloudfront list-key-value-stores \
    --query "KeyValueStoreList.Items[?Name=='sangh-$env'].ARN | [0]" --output text)
  if [[ -z $arn || $arn == None ]]; then
    echo "CloudFront has no store yet: run make apply STACK=$env, then this again." >&2
    return 1
  fi
  secret=$(get ORIGIN_SECRET)
  etag=$(aws cloudfront-keyvaluestore describe-key-value-store --kvs-arn "$arn" --query ETag --output text)
  arn=$arn etag=$etag secret=$secret jq -n '{KvsARN: env.arn, IfMatch: env.etag, Key: "ORIGIN_SECRET", Value: env.secret}' |
    ./aws.sh --json-input cloudfront-keyvaluestore put-key >/dev/null
  echo "copied ORIGIN_SECRET to CloudFront"
}

command=$1
env=$2

case $command in
  fill)
    load_names
    exists JWT_KEY || put JWT_KEY "$(openssl rand -base64 32)"
    exists ORIGIN_SECRET || put ORIGIN_SECRET "$(openssl rand -hex 32)"
    exists INTERNAL_SECRET || put INTERNAL_SECRET "$(openssl rand -hex 32)"
    exists REVIEW_ACCOUNT_CODE || put REVIEW_ACCOUNT_CODE "$(shuf --random-source=/dev/urandom -i 100000-999999 -n 1)"
    exists DATABASE_URL || ask DATABASE_URL
    exists MIGRATOR_DATABASE_URL || ask MIGRATOR_DATABASE_URL
    copy_origin_secret
    ;;
  set)
    if [[ $3 == ORIGIN_SECRET ]]; then
      echo "use make rotate-origin-secret, or requests fail until both sides have the new value" >&2
      exit 1
    fi
    ask "$3"
    echo "Run make restart ENV=$env for the functions to read it."
    ;;
  rotate-origin)
    # The API accepts both values before CloudFront starts sending the new one.
    old=$(get ORIGIN_SECRET)
    put ORIGIN_SECRET_PREVIOUS "$old"
    put ORIGIN_SECRET "$(openssl rand -hex 32)"
    ./restart.sh "$env"
    copy_origin_secret
    echo "The old value still works. To end it, see docs/runbooks/rotate-secrets.md."
    ;;
  *)
    echo "usage: secrets.sh fill|set|rotate-origin <env> [name]" >&2
    exit 1
    ;;
esac
