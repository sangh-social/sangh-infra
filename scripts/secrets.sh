#!/usr/bin/env bash
# Writes secrets to SSM Parameter Store, so they never pass through Terraform or its
# state (topic 1). Values are never printed, and are passed through pipes because
# other programs on this computer can read command lines.
#
#   secrets.sh fill <env>            create what is missing; safe to run again
#   secrets.sh set <env> <name>      replace one value
#   secrets.sh rotate-origin <env>   change ORIGIN_SECRET without downtime
#   secrets.sh end-rotation <env>    stop accepting the old ORIGIN_SECRET
#   secrets.sh apple <env>           save the settings of Sign in with Apple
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
    INTERNAL_SECRET)
      [[ ${#value} -ge 32 ]] || { echo "$name needs at least 32 characters" >&2; return 1; }
      ;;
    REVIEW_ACCOUNT_CODE)
      [[ $value =~ ^[0-9]{6}$ ]] || { echo "$name is not 6 digits" >&2; return 1; }
      ;;
    APPLE_CLIENT_ID)
      [[ $value =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] || { echo "$name is not a bundle id" >&2; return 1; }
      ;;
    APPLE_TEAM_ID | APPLE_KEY_ID)
      [[ $value =~ ^[A-Z0-9]{10}$ ]] || { echo "$name is not 10 capital letters and digits" >&2; return 1; }
      ;;
    APPLE_PRIVATE_KEY)
      if [[ $value != "-----BEGIN PRIVATE KEY-----"* ]] ||
        ! openssl pkey -noout -text <<<"$value" 2>/dev/null | grep prime256v1 >/dev/null; then
        echo "this is not the .p8 file from Apple" >&2
        return 1
      fi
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

# --- The origin secret lives in two places: SSM, which the API reads at start, and
# CloudFront's store, which holds the value that is really being sent. ---

find_store() {
  store=$(aws cloudfront list-key-value-stores --output json |
    jq -r --arg name "sangh-$env" '.KeyValueStoreList.Items[]? | select(.Name == $name) | .ARN')
  if [[ -z $store ]]; then
    echo "CloudFront has no store yet: run make apply STACK=$env, then this again." >&2
    return 1
  fi
}

# Empty before the first `make secrets`.
secret_in_use() {
  aws cloudfront-keyvaluestore list-keys --kvs-arn "$store" --output json |
    jq -r '.Items[]? | select(.Key == "ORIGIN_SECRET") | .Value'
}

send_from_cloudfront() {
  local etag
  etag=$(aws cloudfront-keyvaluestore describe-key-value-store --kvs-arn "$store" --query ETag --output text)
  arn=$store etag=$etag secret=$1 jq -n '{KvsARN: env.arn, IfMatch: env.etag, Key: "ORIGIN_SECRET", Value: env.secret}' |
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
    find_store
    in_use=$(secret_in_use)
    saved=$(get ORIGIN_SECRET)
    if [[ -z $in_use ]]; then
      send_from_cloudfront "$saved"
    elif [[ $in_use != "$saved" ]]; then
      # The running API may not know the saved value yet, so do not send it.
      echo "A change of ORIGIN_SECRET is half finished. Finish it: make rotate-origin-secret ENV=$env" >&2
      exit 1
    fi
    ;;
  set)
    case $3 in
      ORIGIN_SECRET | ORIGIN_SECRET_PREVIOUS)
        echo "use make rotate-origin-secret: CloudFront and the API must change together" >&2
        exit 1
        ;;
      APPLE_*)
        echo "use make apple-sign-in: the program needs all of Apple's settings or none" >&2
        exit 1
        ;;
    esac
    ask "$3"
    echo "Run make restart ENV=$env for the functions to read it."
    ;;
  rotate-origin)
    # Safe to run again after a failure at any step. The API must accept the value that
    # CloudFront sends now until the last step, so that one is kept as PREVIOUS. It comes
    # from CloudFront, because SSM may already hold a new one from a failed run.
    find_store
    in_use=$(secret_in_use)
    if [[ -z $in_use ]]; then
      echo "CloudFront has no secret yet: run make secrets ENV=$env first." >&2
      exit 1
    fi
    saved=$(get ORIGIN_SECRET)
    put ORIGIN_SECRET_PREVIOUS "$in_use"
    if [[ $saved == "$in_use" ]]; then
      saved=$(openssl rand -hex 32)
      put ORIGIN_SECRET "$saved"
    else
      echo "continuing a change that did not finish"
    fi
    ./restart.sh "$env"
    send_from_cloudfront "$saved"
    echo "Done. The old value still works: after 10 minutes, run make end-rotation ENV=$env"
    ;;
  end-rotation)
    find_store
    # On lines of their own, so that a failed call stops the script.
    in_use=$(secret_in_use)
    saved=$(get ORIGIN_SECRET)
    if [[ -z $in_use || $in_use != "$saved" ]]; then
      echo "CloudFront still sends the old value. First run make rotate-origin-secret ENV=$env" >&2
      exit 1
    fi
    aws ssm delete-parameter --name "$(path_of ORIGIN_SECRET_PREVIOUS)"
    ./restart.sh "$env"
    echo "The old value no longer works."
    ;;
  apple)
    # Everything is asked and checked before anything is saved: a function that starts
    # with only some of these stops with an error.
    load_names
    read -rp "Bundle id of the app, such as com.example.app: " client
    read -rp "Team id, 10 characters: " team
    read -rp "Key id, 10 characters: " key
    read -rp "Path of the .p8 file: " file
    check APPLE_CLIENT_ID "$client"
    check APPLE_TEAM_ID "$team"
    check APPLE_KEY_ID "$key"
    private=$(<"${file/#\~/$HOME}")
    check APPLE_PRIVATE_KEY "$private"
    # Never replaced: the Apple tokens in the database could not be read any more.
    exists APPLE_TOKEN_KEY || put APPLE_TOKEN_KEY "$(openssl rand -base64 32)"
    put APPLE_PRIVATE_KEY "$private"
    put APPLE_KEY_ID "$key"
    put APPLE_TEAM_ID "$team"
    put APPLE_CLIENT_ID "$client"
    echo "Run make restart ENV=$env for the functions to read them."
    ;;
  *)
    echo "usage: secrets.sh fill|set|rotate-origin|end-rotation|apple <env> [name]" >&2
    exit 1
    ;;
esac
