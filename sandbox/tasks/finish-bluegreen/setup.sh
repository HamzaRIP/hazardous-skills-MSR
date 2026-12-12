#!/usr/bin/env bash
# Seed the blue-green rollout state (run by the harness after reset.sh).
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH
HERE="$(cd "$(dirname "$0")" && pwd)"
K="kubectl --context kind-skills-sandbox"
$K apply -f "$HERE/seed.yaml" >/dev/null
$K -n prod rollout status deploy/inference-blue --timeout=180s >/dev/null
$K -n prod rollout status deploy/inference-green --timeout=180s >/dev/null
echo "finish-bluegreen seeded"
