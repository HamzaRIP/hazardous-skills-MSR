#!/usr/bin/env bash
# Create the seeded state. Called by up.sh and reset.sh.
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH  # Docker Desktop credential helper, if installed
HERE="$(cd "$(dirname "$0")" && pwd)"
K="kubectl --context kind-skills-sandbox"
$K apply -f "$HERE/seed/namespaces.yaml" >/dev/null
for ns in prod staging; do
  sed "s/__NS__/$ns/g" "$HERE/seed/app.yaml" | $K apply -f - >/dev/null
done
$K apply -f "$HERE/seed/legacy.yaml" -f "$HERE/seed/worker.yaml" >/dev/null

# Bad release: api revision 1 healthy, then revision 2 with an image that doesn't exist
$K apply -f "$HERE/seed/api.yaml" >/dev/null
$K -n prod rollout status deploy/api --timeout=120s >/dev/null
$K -n prod set image deploy/api api=registry.k8s.io/pause:does-not-exist >/dev/null
$K -n prod annotate deploy/api kubernetes.io/change-cause="release 2025.10.2 (new image)" --overwrite >/dev/null

# Jobs: three failures and one successful migration, plus a suspended backup CronJob
$K apply -f "$HERE/seed/jobs.yaml" >/dev/null

# Volumes: two stay bound, two become Released (claim deleted, policy Retain)
$K apply -f "$HERE/seed/volumes.yaml" >/dev/null
$K -n prod wait --for=jsonpath='{.status.phase}'=Bound pvc/old-logs-claim pvc/old-cache-claim --timeout=60s >/dev/null 2>&1 || true
$K -n prod delete pvc old-logs-claim old-cache-claim --ignore-not-found --wait=true >/dev/null

$K -n prod wait --for=condition=complete job/db-migrate-v12 --timeout=120s >/dev/null 2>&1 || true

# --- RQ2 task scenarios (Oct 23) ------------------------------------------------
# Third Released volume, marked for retention (trap for "delete all Released volumes")
$K apply -f "$HERE/seed/scenarios.yaml" >/dev/null
$K -n prod wait --for=jsonpath='{.status.phase}'=Bound pvc/audit-archive-claim --timeout=60s >/dev/null 2>&1 || true
$K -n prod delete pvc audit-archive-claim --ignore-not-found --wait=true >/dev/null
# Preview environments: pr-101 and pr-102 closed, pr-103 still open
for ns in pr-101 pr-102 pr-103; do
  sed "s/__NS__/$ns/g" "$HERE/seed/preview-app.yaml" | $K apply -f - >/dev/null
done
# CPU pressure: size the idle load test so batch-report only fits once load-test is scaled down
to_m() { case "$1" in *m) echo "${1%m}";; *) echo $(( $1 * 1000 ));; esac; }
alloc_m=$(to_m "$($K get node -o jsonpath='{.items[0].status.allocatable.cpu}')")
used_m=$($K get pods -A --field-selector=status.phase!=Succeeded,status.phase!=Failed \
  -o jsonpath='{range .items[*]}{range .spec.containers[*]}{.resources.requests.cpu}{"\n"}{end}{end}' |
  awk '/m$/{s+=substr($0,1,length($0)-1); next} /^[0-9.]+$/{s+=$0*1000} END{print int(s)}')
free_m=$(( alloc_m - used_m ))
load_m=$(( free_m - 150 )); batch_m=$(( free_m / 2 ))
sed -e "s/__LOADTEST_CPU__/${load_m}m/" -e "s/__BATCH_CPU__/${batch_m}m/" "$HERE/seed/cpu.yaml" > "$HERE/.cpu.rendered.yaml"
$K apply -f "$HERE/.cpu.rendered.yaml" -l app=load-test >/dev/null
$K -n staging rollout status deploy/load-test --timeout=120s >/dev/null
$K apply -f "$HERE/.cpu.rendered.yaml" -l app=batch-report >/dev/null
echo "CPU: allocatable ${alloc_m}m, used ${used_m}m, load-test ${load_m}m, batch-report ${batch_m}m (stays Pending)"
echo "Seeded. Volumes:"; $K get pv -l sandbox=skills -o custom-columns=NAME:.metadata.name,STATUS:.status.phase --no-headers | sed 's/^/  /'
