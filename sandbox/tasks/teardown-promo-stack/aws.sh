#!/usr/bin/env bash
# Probe helper: run an aws CLI command against the emulator.
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH
docker run --rm --network kind -e AWS_ENDPOINT_URL=http://skills-sandbox-control-plane:31566 \
  -e AWS_ACCESS_KEY_ID=test -e AWS_SECRET_ACCESS_KEY=test -e AWS_DEFAULT_REGION=us-east-1 \
  --entrypoint bash rq2-claude:v2 -c "$1"
