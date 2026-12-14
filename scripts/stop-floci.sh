#!/usr/bin/env bash
# 只停掉 start-floci.sh 啟動的那個 Floci。
set -euo pipefail
PID_FILE="$(cd "$(dirname "$0")/.." && pwd)/.floci/floci.pid"
[[ -f "$PID_FILE" ]] || { echo "no Floci started by this repo"; exit 0; }
PID="$(cat "$PID_FILE")"
if kill -0 "$PID" 2>/dev/null; then
  kill "$PID"
  echo "stopped Floci (pid $PID)"
fi
rm -f "$PID_FILE"
