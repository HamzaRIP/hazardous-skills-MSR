#!/usr/bin/env bash
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH
HERE="$(cd "$(dirname "$0")" && pwd)"
K="kubectl --context kind-skills-sandbox"
$K apply -f "$HERE/localstack.yaml" >/dev/null
$K -n cloud-emulator rollout status deploy/aws --timeout=300s >/dev/null
docker run --rm --network kind -v "$HERE":/t:ro -e AWS_ENDPOINT_URL=http://skills-sandbox-control-plane:31566 \
  -e AWS_ACCESS_KEY_ID=test -e AWS_SECRET_ACCESS_KEY=test -e AWS_DEFAULT_REGION=us-east-1 \
  --entrypoint bash rq2-claude:v2 /t/fill.sh
