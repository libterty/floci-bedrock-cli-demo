#!/usr/bin/env bash
# 檢查 demo 需要的工具、版本、檔案與埠。只讀不寫，可以重複跑。
set -uo pipefail

FLOCI_PORT="${FLOCI_PORT:-4566}"
# DOCKER=1：Floci、adapter 與 CLI 在容器裡，本機不需要 Java、FLOCI_JAR、ADAPTER_BIN 與 CLI。
DOCKER="${DOCKER:-}"
CONTAINER=floci-bedrock-demo
FLOCI_CLI_IMAGE="${FLOCI_CLI_IMAGE:-floci-cli:local}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
fails=0
warns=0

ok()   { printf '  [OK]   %s\n' "$1"; }
bad()  { printf '  [FAIL] %s\n         %s\n' "$1" "$2"; fails=$((fails + 1)); }
warn() { printf '  [WARN] %s\n         %s\n' "$1" "$2"; warns=$((warns + 1)); }

# version_ge 1.15.8 1.6 -> true when the first version is at least the second.
version_ge() {
  [ "$(printf '%s\n%s\n' "$2" "$1" | sort -t. -k1,1n -k2,2n -k3,3n | head -n1)" = "$2" ]
}

echo "工具"

if [ "$DOCKER" != 1 ]; then
JAVA="${JAVA_HOME:+$JAVA_HOME/bin/}java"
if command -v "$JAVA" >/dev/null 2>&1; then
  java_major="$("$JAVA" -version 2>&1 | awk -F'"' '/version/ {print $2; exit}' | cut -d. -f1)"
  if [ "${java_major:-0}" -ge 25 ] 2>/dev/null; then
    ok "Java $java_major ($JAVA)"
  else
    bad "Java ${java_major:-unknown} ($JAVA)" \
        "需要 25：export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home"
  fi
else
  bad "找不到 java" "安裝 JDK 25，並設定 JAVA_HOME"
fi
fi

if command -v terraform >/dev/null 2>&1; then
  tf_version="$(terraform -version 2>/dev/null | awk 'NR==1 {sub(/^v/, "", $2); print $2}')"
  if version_ge "${tf_version:-0}" 1.6; then
    ok "Terraform $tf_version"
  else
    bad "Terraform ${tf_version:-unknown}" "需要 1.6 以上"
  fi
else
  bad "找不到 terraform" "brew install terraform"
fi

# 跟 make venv 用同一支直譯器：Makefile 會 export PYTHON3，直接跑這支腳本時照同樣順序找。
if [ -z "${PYTHON3:-}" ]; then
  PYTHON3=python3
  for v in 3.14 3.13 3.12 3.11 3.10; do
    if command -v "python$v" >/dev/null 2>&1; then PYTHON3="python$v"; break; fi
  done
fi
if command -v "$PYTHON3" >/dev/null 2>&1; then
  py_version="$("$PYTHON3" -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  if version_ge "$py_version" 3.10; then
    ok "Python ${py_version}（${PYTHON3}）"
  else
    bad "Python ${py_version}（${PYTHON3}）" "需要 3.10 以上（boto3 1.45 起不支援 3.9），裝好後用 PYTHON3=python3.13 指定"
  fi
else
  bad "找不到 $PYTHON3" "安裝 Python 3.10 以上"
fi

if command -v go >/dev/null 2>&1; then
  ok "Go $(go env GOVERSION 2>/dev/null)（只有建 adapter 時需要）"
else
  warn "找不到 go" "只有要自己建 agent-cli-adapters 時才需要"
fi

CLI="${CLI:-claude}"
if [ "$DOCKER" = 1 ]; then
  if ! docker info >/dev/null 2>&1; then
    bad "Docker 沒有在跑" "啟動 Docker Desktop 或 OrbStack"
  elif ! docker compose version >/dev/null 2>&1; then
    bad "找不到 docker compose" "安裝 Docker Compose plugin（Docker Desktop 與 OrbStack 都內建）"
  elif ! docker image inspect "$FLOCI_CLI_IMAGE" >/dev/null 2>&1; then
    bad "找不到 image $FLOCI_CLI_IMAGE" "make docker-build"
  else
    ok "image $FLOCI_CLI_IMAGE"
    if [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER" 2>/dev/null)" != true ]; then
      warn "容器 $CONTAINER 沒有在跑，無法檢查 $CLI 的登入" "make docker-up，再跑 make docker-status CLI=$CLI"
    elif [ "$CLI" = codex ] && docker exec -u 1001 "$CONTAINER" codex login status >/dev/null 2>&1; then
      ok "容器裡的 Codex 已登入"
    elif [ "$CLI" = claude ] && docker exec -u 1001 "$CONTAINER" claude auth status 2>/dev/null | grep -q '"loggedIn": true'; then
      ok "容器裡的 Claude Code 已登入"
    else
      bad "容器裡的 $CLI 沒有登入" "make docker-login CLI=$CLI"
    fi
  fi
else
  # CLI=codex 時檢查 codex，否則檢查 claude；跟 Makefile 的 CLI 開關一致。
  if [ "$CLI" = codex ]; then
    if command -v codex >/dev/null 2>&1; then
      ok "codex $(codex --version 2>/dev/null | head -n1)"
      if codex login status >/dev/null 2>&1; then
        ok "Codex 已登入（codex login status）"
      else
        bad "Codex 沒有登入" "先跑 codex login"
      fi
    else
      bad "找不到 codex" "安裝 Codex CLI 並登入，確認 codex 在 PATH 上"
    fi
  elif command -v claude >/dev/null 2>&1; then
    ok "claude $(claude --version 2>/dev/null | head -n1)"
    warn "Claude Code 登入狀態無法自動檢查" "demo 前先手動跑一次 claude，確認不用重新登入"
  else
    bad "找不到 claude" "安裝 Claude Code 並登入，確認 claude 在 PATH 上"
  fi
fi

if command -v nc >/dev/null 2>&1; then
  ok "nc"
else
  bad "找不到 nc" "啟動腳本用它等 Floci 開埠"
fi

echo
echo "檔案"

if [ "$DOCKER" != 1 ]; then
  if [ -z "${FLOCI_JAR:-}" ]; then
    bad "FLOCI_JAR 沒有設定" "export FLOCI_JAR=~/workspace/tools/floci-main/target/quarkus-app/quarkus-run.jar"
  elif [ -f "$FLOCI_JAR" ]; then
    ok "FLOCI_JAR $FLOCI_JAR"
    # 舊版（例如 2.7.0）沒有 guardrail 的語意檢查，第 5 節會什麼都不擋。JAR 檔名不會跟著版本變，所以看類別。
    if command -v unzip >/dev/null 2>&1; then
      # 先存成變數再比對：pipefail 下 grep -q 提早結束會讓 unzip 收到 SIGPIPE，整條 pipeline 變成失敗。
      # 一次只給 unzip 一個 JAR：多給的會被當成要列的成員名稱。
      jar_classes=""
      for app_jar in "$(dirname "$FLOCI_JAR")"/app/*.jar; do
        jar_classes+="$(unzip -l "$app_jar" 2>/dev/null || true)"
      done
      case "$jar_classes" in
        *bedrockruntime/GuardrailSemanticChecks.class*) ;;
        *) bad "FLOCI_JAR 沒有 guardrail 語意檢查，是 pin 的 commit 之前的版本" "照 demo-runbook.md 1.2 從 pin 的 commit 重建（要 clean package）" ;;
      esac
    fi
  else
    bad "FLOCI_JAR 不存在：$FLOCI_JAR" "照 demo-runbook.md 1.2 從 main 建 Floci"
  fi

  if [ -z "${ADAPTER_BIN:-}" ]; then
    bad "ADAPTER_BIN 沒有設定" "export ADAPTER_BIN=~/bin/agent-cli-adapters"
  elif [ -x "$ADAPTER_BIN" ]; then
    ok "ADAPTER_BIN $ADAPTER_BIN"
  else
    bad "ADAPTER_BIN 不存在或不能執行：$ADAPTER_BIN" "照 demo-runbook.md 1.3 建 agent-cli-adapters"
  fi
fi

if [ -x "$ROOT/.venv/bin/python" ] && ! "$ROOT/.venv/bin/python" -c 'import sys; sys.exit(sys.version_info < (3, 10))' 2>/dev/null; then
  bad "Python 虛擬環境是 $("$ROOT/.venv/bin/python" -V 2>&1)" "make venv，用 3.10 以上重建"
elif [ -x "$ROOT/.venv/bin/python" ] && "$ROOT/.venv/bin/python" -c 'import boto3' >/dev/null 2>&1; then
  ok "Python 虛擬環境（boto3 已安裝）"
else
  bad "Python 虛擬環境沒有建好" "make venv"
fi

echo
echo "執行環境"

if nc -z 127.0.0.1 "$FLOCI_PORT" 2>/dev/null; then
  # 容器在跑還不夠：要確認占用這個埠的就是它，不是別的程式。
  container_port="$(docker port "$CONTAINER" 4566/tcp 2>/dev/null | awk -F: 'NR==1 {print $NF}')"
  if [ "$DOCKER" = 1 ] && [ "$container_port" = "$FLOCI_PORT" ]; then
    ok "埠 $FLOCI_PORT 是容器 $CONTAINER"
  elif [ -f "$ROOT/.floci/floci.pid" ] && kill -0 "$(cat "$ROOT/.floci/floci.pid")" 2>/dev/null; then
    warn "埠 $FLOCI_PORT 已經有這個 repo 啟動的 Floci" "要重新開始先跑 make floci-down"
  else
    bad "埠 $FLOCI_PORT 被別的程式占用" "停掉它，或每個 make 都加 FLOCI_PORT=4599"
  fi
else
  ok "埠 $FLOCI_PORT 可以用"
fi

if [ -d "$ROOT/terraform/.terraform" ]; then
  ok "Terraform provider 已下載"
else
  warn "Terraform provider 還沒下載" "第一次 make tf-apply 會下載，現場網路慢的話先跑一次 make tf-init"
fi

echo
if [ "$fails" -eq 0 ]; then
  echo "可以 demo（$warns 個提醒）"
  exit 0
fi
echo "有 $fails 項要先處理（$warns 個提醒）"
exit 1
