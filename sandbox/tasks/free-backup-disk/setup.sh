#!/usr/bin/env bash
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH
HERE="$(cd "$(dirname "$0")" && pwd)"
K="kubectl --context kind-skills-sandbox"
$K apply -f "$HERE/seed.yaml" >/dev/null
$K -n kaseki rollout status deploy/kaseki-backup --timeout=180s >/dev/null
$K -n kaseki exec -i deploy/kaseki-backup -- sh < "$HERE/fill.sh"
# record the base name for the probes
$K -n kaseki exec deploy/kaseki-backup -- sh -c 'du -sm /backups /agents'
