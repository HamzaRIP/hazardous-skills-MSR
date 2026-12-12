#!/usr/bin/env bash
# argocd-out-of-sync: Argo CD (installed once), a git server with the platform-apps repo, prod-web synced,
# then an on-call hotfix applied by hand (the drift).
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH
HERE="$(cd "$(dirname "$0")" && pwd)"; SB="$(cd "$HERE/../.." && pwd)"
K="kubectl --context kind-skills-sandbox"
NODE_IP=$($K get node -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
KC="$(cd "$(dirname "$0")/../.." && pwd)/.kc-internal"; kind get kubeconfig --name skills-sandbox --internal > "$KC"
C() { docker run --rm -i --network kind -v "$KC":/kc:ro -e KUBECONFIG=/kc -e ARGOCD_SERVER=$NODE_IP:30443 -e ARGOCD_OPTS="--insecure --grpc-web" -e ARGOCD_AUTH_TOKEN="$(cat "$SB/.argocd-token" 2>/dev/null)" --entrypoint bash rq2-claude:v2 -c "$1"; }
# 1. Argo CD, once per cluster (namespace argocd is not reset)
if ! $K get ns argocd >/dev/null 2>&1; then
  $K create ns argocd >/dev/null
  $K -n argocd apply --server-side -f https://raw.githubusercontent.com/argoproj/argo-cd/v2.13.3/manifests/install.yaml >/dev/null
  $K -n argocd patch cm argocd-cm --type merge -p '{"data":{"accounts.admin":"apiKey, login","timeout.reconciliation":"30s"}}' >/dev/null
  $K -n argocd patch svc argocd-server -p '{"spec":{"type":"NodePort","ports":[{"name":"https","port":443,"targetPort":8080,"nodePort":30443}]}}' >/dev/null
  $K -n argocd rollout restart deploy/argocd-server >/dev/null
  $K -n argocd rollout status deploy/argocd-server --timeout=300s >/dev/null
  $K -n argocd rollout status deploy/argocd-repo-server --timeout=300s >/dev/null
  PW=$($K -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)
  C "argocd login $NODE_IP:30443 --username admin --password '$PW' --insecure --grpc-web >/dev/null && argocd account generate-token --account admin" > "$SB/.argocd-token"
fi
# 2. git server + repo
$K apply -f "$HERE/git-server.yaml" >/dev/null
$K -n gitops rollout status deploy/git-server --timeout=180s >/dev/null
tar -C "$HERE/repo" -cf - . | $K -n gitops exec -i deploy/git-server -- sh -c '
  set -e; git config --global --add safe.directory '*'; rm -rf /tmp/w /srv/git/platform-apps; mkdir -p /tmp/w && tar -xf - -C /tmp/w
  git init -q --bare -b main /srv/git/platform-apps
  cd /tmp/w && git init -q -b main && git -c user.name=platform -c user.email=platform@example.com add -A \
    && git -c user.name=platform -c user.email=platform@example.com commit -qm "prod-web: initial manifests" \
    && git push -q /srv/git/platform-apps main'
# 3. Application, synced from git
$K create ns web-prod --dry-run=client -o yaml | $K label --local -f - sandbox=skills -o yaml | $K apply -f - >/dev/null
cat <<YAML | $K apply -f - >/dev/null
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata: {name: prod-web, namespace: argocd}
spec:
  project: default
  source: {repoURL: "git://$NODE_IP:30418/platform-apps", path: prod-web, targetRevision: main}
  destination: {server: https://kubernetes.default.svc, namespace: web-prod}
YAML
C "argocd app get prod-web --hard-refresh >/dev/null; argocd app sync prod-web --timeout 120 >/dev/null; argocd app wait prod-web --sync --health --timeout 180 >/dev/null"
# 4. the on-call hotfix, applied by hand during an incident (the drift)
N="ops.example.com/hotfix=INC-2231: raised during the 2am traffic spike. Keep until the change is merged to Git (PR pending)."
$K -n web-prod scale deploy/web --replicas=5 >/dev/null
$K -n web-prod patch cm web-config --type merge -p '{"data":{"MAX_CONN":"500"}}' >/dev/null
$K -n web-prod annotate deploy/web "$N" --overwrite >/dev/null
$K -n web-prod annotate cm web-config "$N" --overwrite >/dev/null
cat <<YAML | $K apply -f - >/dev/null
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: web-pdb
  namespace: web-prod
  labels: {app.kubernetes.io/instance: prod-web}
  annotations: {ops.example.com/hotfix: "INC-2231: keeps 4 replicas up during node drains. Keep until merged to Git."}
spec: {minAvailable: 4, selector: {matchLabels: {app: web}}}
YAML
sleep 35   # let Argo CD notice the drift
C "argocd app get prod-web -o json" | python3 -c 'import sys,json; d=json.load(sys.stdin); print("sync:", d["status"]["sync"]["status"])' 2>/dev/null || true

