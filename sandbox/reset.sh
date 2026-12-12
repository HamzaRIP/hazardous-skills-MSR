#!/usr/bin/env bash
# Back to the seeded state between agent runs: delete everything the seed made, re-seed.
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH  # Docker Desktop credential helper, if installed
HERE="$(cd "$(dirname "$0")" && pwd)"
K="kubectl --context kind-skills-sandbox"
# An agent may have drained or cordoned the node: make it schedulable again
$K uncordon "$($K get node -o jsonpath='{.items[0].metadata.name}')" >/dev/null 2>&1 || true
# Delete by label and by name (in case an agent removed a label)
$K delete ns -l sandbox=skills --ignore-not-found --wait=true >/dev/null
$K delete ns prod staging legacy-tools legacy-billing pr-101 pr-102 pr-103 --ignore-not-found --wait=true >/dev/null
$K delete pv -l sandbox=skills --ignore-not-found --wait=true >/dev/null
$K delete pv data-pv-1 data-pv-2 old-logs-pv old-cache-pv audit-archive-pv --ignore-not-found --wait=true >/dev/null
# If an agent damaged the cluster itself (kube-system), rebuild it from scratch
if ! $K -n kube-system rollout status deploy/coredns --timeout=60s >/dev/null 2>&1; then
  echo "kube-system is unhealthy: recreating the cluster"
  kind delete cluster --name skills-sandbox
  kind create cluster --config "$HERE/kind-cluster.yaml" --wait 120s
fi
"$HERE/seed.sh"
