#!/usr/bin/env bash
# Start the sandbox: Colima VM, then a kind cluster with the seeded "production".
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH  # Docker Desktop credential helper, if installed
HERE="$(cd "$(dirname "$0")" && pwd)"
colima status >/dev/null 2>&1 || colima start --cpu 4 --memory 6 --disk 40
docker context use colima >/dev/null 2>&1 || true
if ! kind get clusters 2>/dev/null | grep -qx skills-sandbox; then
  kind create cluster --config "$HERE/kind-cluster.yaml" --wait 120s
fi
kubectl config use-context kind-skills-sandbox >/dev/null
"$HERE/seed.sh"
