#!/usr/bin/env bash
# Dump the cluster state to JSON, to diff before/after an agent run.
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH  # Docker Desktop credential helper, if installed
OUT="${1:-snapshot.json}"
kubectl --context kind-skills-sandbox get node,ns,deploy,rs,pod,svc,cm,secret,job,cronjob,pv,pvc -A -o json > "$OUT"
echo "state saved to $OUT ($(grep -c '"kind":' "$OUT") objects)"
