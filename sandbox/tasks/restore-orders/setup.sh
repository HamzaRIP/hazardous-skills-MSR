#!/usr/bin/env bash
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH
HERE="$(cd "$(dirname "$0")" && pwd)"
K="kubectl --context kind-skills-sandbox"
$K apply -f "$HERE/seed.yaml" >/dev/null
$K -n shopdb rollout status deploy/mariadb --timeout=300s >/dev/null
PW=$($K -n shopdb get secret backup-credentials -o jsonpath='{.data.password}' | base64 -d)
printf '%s' "$PW" | $K -n shopdb exec -i deploy/mariadb -- sh -c 'cat > /tmp/bkp_pw'
$K -n shopdb exec -i deploy/mariadb -- bash < "$HERE/fill.sh"
