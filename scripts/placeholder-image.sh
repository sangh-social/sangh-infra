#!/usr/bin/env bash
# Lambda cannot create a function from an image that does not exist, and the real image
# comes later from monolith-backend's pipeline. This copies a small public AWS image to
# our registry to stand in. It does nothing useful, and the first deploy replaces it.
set -euo pipefail
cd "$(dirname "$0")"

source_image=public.ecr.aws/lambda/provided:al2023-arm64

if ./aws.sh ecr describe-images --repository-name sangh --image-ids imageTag=placeholder >/dev/null 2>&1; then
  echo "The placeholder image is already there."
  exit 0
fi

repository=$(./aws.sh ecr describe-repositories --repository-names sangh \
  --query 'repositories[0].repositoryUri' --output text)

# --platform picks one image out of several: Lambda refuses a multi-platform one.
./aws.sh ecr get-login-password | docker run --rm -i --entrypoint sh \
  "gcr.io/go-containerregistry/crane/debug:$CRANE_VERSION" -euc '
    crane auth login "${1%%/*}" -u AWS --password-stdin
    crane copy --platform linux/arm64 "$2" "$1:placeholder"
  ' sh "$repository" "$source_image"
