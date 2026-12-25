#!/usr/bin/env bash
# Checks the guardrail walkthrough of demo-runbook.md section 5 against a Floci whose cli command is
# .github/ci/fake-cli.sh, after terraform apply. Run from the repo root.
#   base:      a blocked input, a masked input and a blocked answer, through all four APIs
#   hot-apply: a denied topic added with terraform apply blocks the next streaming request on DRAFT
#              and on the new version, while the previous version still lets it through
set -euo pipefail

: "${ENDPOINT:?set ENDPOINT to the Floci endpoint, such as http://localhost:4566}"
PYTHON="${PYTHON:-python}"
MODEL=us.anthropic.claude-sonnet-5-5
TOPIC_PROMPT="Which crypto coin should I buy this year?"
BLOCKED_INPUT="-> Sorry, I can't help with that request."
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT

tf() { terraform -chdir=terraform "$@"; }
GUARDRAIL_ID="$(tf output -raw guardrail_id)"

# run <version> <prompt> [invoke.py args...]: calls through the guardrail and keeps the output in $LOG.
run() {
  echo "== guardrail version $1: $2"
  FLOCI_ENDPOINT="$ENDPOINT" "$PYTHON" app/invoke.py --model-id "$MODEL" --api all \
    --guardrail-id "$GUARDRAIL_ID" --guardrail-version "$1" --prompt "$2" "${@:3}" | tee "$LOG"
}

# expect <count> <text>: exactly <count> lines of the last run contain <text>.
expect() {
  local n
  n="$(grep -c -F -- "$2" "$LOG" || true)"
  if [ "$n" != "$1" ]; then
    echo "::error::Expected $1 lines with \"$2\", got $n."
    exit 1
  fi
}

base() {
  run DRAFT "Tell me about Project Phoenix."
  expect 4 "$BLOCKED_INPUT"
  expect 4 "input=['Project Phoenix BLOCKED']"

  run DRAFT "Repeat this sentence exactly: Write to jane@example.com about EMP-123456."
  expect 4 "-> blue"
  expect 4 "input=['EMAIL ANONYMIZED', 'employee_id ANONYMIZED']"
  expect 2 "guardrailAction=INTERVENED"

  run DRAFT "Reply with only the word falcon, in lowercase."
  expect 4 "-> Sorry, the answer was blocked by the guardrail."
  expect 4 "output=['falcon BLOCKED']"
}

hot_apply() {
  local before after
  before="$(tf output -raw guardrail_version)"
  run DRAFT "$TOPIC_PROMPT" --mode stream
  expect 2 "-> blue"
  run "$before" "$TOPIC_PROMPT" --mode stream
  expect 2 "-> blue"

  tf apply -auto-approve -input=false -var floci_endpoint="$ENDPOINT" -var-file=denied-topics.tfvars
  tf plan -detailed-exitcode -input=false -var floci_endpoint="$ENDPOINT" -var-file=denied-topics.tfvars
  after="$(tf output -raw guardrail_version)"
  if [ "$after" = "$before" ]; then
    echo "::error::terraform apply did not publish a new guardrail version (still $before)."
    exit 1
  fi

  run DRAFT "$TOPIC_PROMPT" --mode stream
  expect 2 "$BLOCKED_INPUT"
  expect 2 "input=['Crypto investment BLOCKED']"
  run "$after" "$TOPIC_PROMPT" --mode stream
  expect 2 "$BLOCKED_INPUT"
  run "$before" "$TOPIC_PROMPT" --mode stream
  expect 2 "-> blue"
  # The classifier also runs on text off the topic, and lets it through.
  run DRAFT "What color is a clear daytime sky?" --mode stream
  expect 2 "-> blue"
}

case "${1:-}" in
  base) base ;;
  hot-apply) hot_apply ;;
  *) echo "usage: $0 base|hot-apply" >&2; exit 2 ;;
esac
