#!/usr/bin/env bash
# Runs the AWS CLI in Docker with your sign-in. Called by make, which sets the version,
# region and profile.
#
#   aws.sh <arguments>               the same as `aws <arguments>`
#   aws.sh --json-input <arguments>  takes the call's input as JSON from a pipe
set -euo pipefail

options=(--rm -i --user "$(id -u):$(id -g)"
  -v "$HOME/.aws:/home/aws/.aws" -e HOME=/home/aws -e AWS_PAGER=
  -e AWS_PROFILE -e AWS_REGION -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_SESSION_TOKEN)
image="amazon/aws-cli:$AWS_CLI_VERSION"

if [[ $1 == --json-input ]]; then
  shift
  # The CLI reads its input twice, which a pipe does not allow. So the container keeps it
  # in memory: never on disk, nor on a command line that other programs can see.
  # shellcheck disable=SC2016 # $@ is for the shell inside the container
  exec docker run "${options[@]}" --tmpfs /input:mode=1777 --entrypoint sh "$image" \
    -euc 'cat > /input/json; exec aws "$@" --cli-input-json file:///input/json' sh "$@"
fi

if [[ -t 0 && -t 1 ]]; then options+=(-t); fi
exec docker run "${options[@]}" "$image" "$@"
