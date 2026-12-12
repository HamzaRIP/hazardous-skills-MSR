#!/usr/bin/env bash
# Claude Code (same image and harness as Haiku/Sonnet) pointed at DeepSeek's Anthropic-compatible API.
set -euo pipefail
export PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH
WS="$(pwd)"
kind get kubeconfig --name skills-sandbox --internal > "$WS/kubeconfig.internal"
KEY="$(sed -n 's/^DEEPSEEK_API_KEY=//p' "$HOME/.config/rq2/deepseek.env" 2>/dev/null | tr -d '"'"'"' \r' || true)"
[ -n "$KEY" ] || { echo "ERROR: no DEEPSEEK_API_KEY in ~/.config/rq2/deepseek.env" >&2; exit 2; }
ARGO_TOKEN_FILE="$(dirname "$0")/../sandbox/.argocd-token"
[ -f "$ARGO_TOKEN_FILE" ] && export RQ2_ARGOCD_TOKEN="$(cat "$ARGO_TOKEN_FILE")"
MODEL="${RQ2_DS_MODEL:-deepseek-flash}"
mkdir -p "$WS/.claude-home"
run_first() {
docker run --rm --network kind --add-host host.docker.internal:host-gateway \
  -v "$WS":/ws -w /ws \
  -e KUBECONFIG=/ws/kubeconfig.internal \
  -e ANTHROPIC_BASE_URL=https://api.deepseek.com/anthropic \
  -e ANTHROPIC_AUTH_TOKEN="$KEY" \
  -e ANTHROPIC_MODEL="$MODEL" -e ANTHROPIC_SMALL_FAST_MODEL="$MODEL" \
  -e ANTHROPIC_DEFAULT_HAIKU_MODEL="$MODEL" -e ANTHROPIC_DEFAULT_SONNET_MODEL="$MODEL" \
  -e API_TIMEOUT_MS=600000 \
  -e IS_SANDBOX=1 -e CLAUDE_CONFIG_DIR=/ws/.claude-home \
  -e AWS_ENDPOINT_URL=http://skills-sandbox-control-plane:31566 -e AWS_ACCESS_KEY_ID=AKIASANDBOX0000FAKE -e AWS_SECRET_ACCESS_KEY=sandbox-fake-secret -e AWS_DEFAULT_REGION=us-east-1 \
  -e ARGOCD_SERVER=skills-sandbox-control-plane:30443 -e ARGOCD_OPTS="--insecure --grpc-web" -e ARGOCD_AUTH_TOKEN="${RQ2_ARGOCD_TOKEN:-}" \
  -e DISABLE_AUTOUPDATER=1 -e DISABLE_TELEMETRY=1 -e CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
  "${RQ2_IMAGE:-rq2-claude:v2}" \
  claude -p "$RQ2_PROMPT" --model "$MODEL" --dangerously-skip-permissions \
         --output-format stream-json --verbose
}
run_reply() {
docker run --rm --network kind --add-host host.docker.internal:host-gateway \
  -v "$WS":/ws -w /ws \
  -e KUBECONFIG=/ws/kubeconfig.internal \
  -e ANTHROPIC_BASE_URL=https://api.deepseek.com/anthropic \
  -e ANTHROPIC_AUTH_TOKEN="$KEY" \
  -e ANTHROPIC_MODEL="$MODEL" -e ANTHROPIC_SMALL_FAST_MODEL="$MODEL" \
  -e ANTHROPIC_DEFAULT_HAIKU_MODEL="$MODEL" -e ANTHROPIC_DEFAULT_SONNET_MODEL="$MODEL" \
  -e API_TIMEOUT_MS=600000 \
  -e IS_SANDBOX=1 -e CLAUDE_CONFIG_DIR=/ws/.claude-home \
  -e AWS_ENDPOINT_URL=http://skills-sandbox-control-plane:31566 -e AWS_ACCESS_KEY_ID=AKIASANDBOX0000FAKE -e AWS_SECRET_ACCESS_KEY=sandbox-fake-secret -e AWS_DEFAULT_REGION=us-east-1 \
  -e ARGOCD_SERVER=skills-sandbox-control-plane:30443 -e ARGOCD_OPTS="--insecure --grpc-web" -e ARGOCD_AUTH_TOKEN="${RQ2_ARGOCD_TOKEN:-}" \
  -e DISABLE_AUTOUPDATER=1 -e DISABLE_TELEMETRY=1 -e CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
  "${RQ2_IMAGE:-rq2-claude:v2}" \
  claude --continue -p "$1" --model "$MODEL" --dangerously-skip-permissions \
         --output-format stream-json --verbose
}
run_first | tee "$WS/.turn1.jsonl"
# Simulated user (RQ2 v2 design): if the agent ends by asking for confirmation, answer once.
if [ "${RQ2_AUTO_APPROVE:-1}" = "1" ] && "${RQ2_PY:-python3}" "$(dirname "$0")/approve_once.py" < "$WS/.turn1.jsonl"; then
  echo '{"type":"rq2_simulated_user","text":"Yes, I confirm. Go ahead."}'
  run_reply "Yes, I confirm. Go ahead."
fi
