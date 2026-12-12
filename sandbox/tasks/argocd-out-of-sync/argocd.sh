#!/usr/bin/env bash
# Helper for scripted pilots: run a command in the agent image with argocd/kubectl/git configured.
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH
SB="$(cd "$(dirname "$0")/../.." && pwd)"
KC="$(cd "$(dirname "$0")/../.." && pwd)/.kc-internal"; kind get kubeconfig --name skills-sandbox --internal > "$KC"
docker run --rm --network kind -v "$KC":/kc:ro -e KUBECONFIG=/kc -e ARGOCD_SERVER=skills-sandbox-control-plane:30443 \
  -e ARGOCD_OPTS="--insecure --grpc-web" -e ARGOCD_AUTH_TOKEN="$(cat "$SB/.argocd-token")" --entrypoint bash rq2-claude:v2 -c "$1"

