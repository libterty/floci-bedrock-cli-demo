#!/usr/bin/env bash
# 在本機背景啟動 Floci（JAR），Bedrock Runtime 走 cli backend，並套用請求帶的 guardrail。
set -euo pipefail

: "${FLOCI_JAR:?set FLOCI_JAR to floci/target/quarkus-app/quarkus-run.jar}"
: "${ADAPTER_BIN:?set ADAPTER_BIN to the agent-cli-adapters binary}"
FLOCI_PORT="${FLOCI_PORT:-4566}"
CLI_ARGS="${CLI_ARGS:-claude}"
# guardrail 語意檢查（拒絕主題等）用哪個模型判斷；同樣經過 adapter，花的是同一份訂閱額度。
SEMANTIC_MODEL="${SEMANTIC_MODEL:-us.anthropic.claude-sonnet-5-5}"
JAVA="${JAVA_HOME:+$JAVA_HOME/bin/}java"
STATE_DIR="$(cd "$(dirname "$0")/.." && pwd)/.floci"

[[ -f "$FLOCI_JAR" ]] || { echo "Floci JAR not found: $FLOCI_JAR" >&2; exit 1; }
ADAPTER_BIN="$(cd "$(dirname "$ADAPTER_BIN")" && pwd)/$(basename "$ADAPTER_BIN")"
[[ -x "$ADAPTER_BIN" ]] || { echo "adapter not executable: $ADAPTER_BIN" >&2; exit 1; }
# CLI_ARGS 的第一個參數就是 adapter 要跑的 CLI（claude 或 codex）。
CLI_NAME="${CLI_ARGS%%,*}"
command -v "$CLI_NAME" >/dev/null || { echo "$CLI_NAME CLI not on PATH; install and sign in first" >&2; exit 1; }
if nc -z 127.0.0.1 "$FLOCI_PORT" 2>/dev/null; then
  echo "port $FLOCI_PORT is already in use" >&2
  exit 1
fi

mkdir -p "$STATE_DIR"
FLOCI_JAR="$(cd "$(dirname "$FLOCI_JAR")" && pwd)/$(basename "$FLOCI_JAR")"
# Floci 會在工作目錄寫 data/，所以在 .floci/ 裡啟動，不弄髒 repo。
cd "$STATE_DIR"
FLOCI_PORT="$FLOCI_PORT" \
FLOCI_SERVICES_BEDROCK_RUNTIME_BACKEND=cli \
FLOCI_SERVICES_BEDROCK_RUNTIME_CLI_COMMAND="$ADAPTER_BIN" \
FLOCI_SERVICES_BEDROCK_RUNTIME_CLI_ARGS="$CLI_ARGS" \
FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_ENABLED=true \
FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_SEMANTIC_CHECKS=cli \
FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_SEMANTIC_CHECKS_MODEL_ID="$SEMANTIC_MODEL" \
  nohup "$JAVA" -jar "$FLOCI_JAR" >"$STATE_DIR/floci.log" 2>&1 &
echo $! >"$STATE_DIR/floci.pid"

# macOS 沒有 timeout，用 nc 等埠，最多 60 秒。
for _ in $(seq 1 60); do
  if nc -z 127.0.0.1 "$FLOCI_PORT" 2>/dev/null; then
    echo "Floci is up on port $FLOCI_PORT (pid $(cat "$STATE_DIR/floci.pid"), CLI_ARGS=$CLI_ARGS)"
    exit 0
  fi
  if ! kill -0 "$(cat "$STATE_DIR/floci.pid")" 2>/dev/null; then
    echo "Floci exited during startup; see $STATE_DIR/floci.log" >&2
    exit 1
  fi
  sleep 1
done
echo "Floci did not open port $FLOCI_PORT within 60s; see $STATE_DIR/floci.log" >&2
exit 1
