#!/bin/sh
# Stands in for agent-cli-adapters in CI, where no Claude Code or Codex is signed in:
# answers every request with the same text, as cli protocol v1 events.
cat > /dev/null
echo '{"contentBlockDelta":{"delta":{"text":"blue"}}}'
echo '{"messageStop":{"stopReason":"end_turn"}}'
echo '{"metadata":{"usage":{"inputTokens":8,"outputTokens":1},"metrics":{"latencyMs":1}}}'
