#!/usr/bin/env bash
# Build the agent image used by every run (tag rq2-claude:v2, as the scripts expect).
set -euo pipefail
cd "$(dirname "$0")"
docker build -f Dockerfile -t rq2-claude:v2 .
