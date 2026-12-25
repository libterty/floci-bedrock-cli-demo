#!/bin/sh
# Stands in for agent-cli-adapters in CI, where no Claude Code or Codex is signed in.
# Answers as cli protocol v1 events:
# - Floci's guardrail classifier request (semantic checks): each denied topic asked is detected when the
#   guarded texts mention "crypto", otherwise not. Only topics are answered: the demo's guardrail asks
#   the classifier about nothing else.
# - A request that mentions "falcon": the answer "falcon", which the demo's guardrail blocks on output.
# - Every other request: the answer "blue".
input="$(cat)"

answer() {
  printf '{"contentBlockDelta":{"delta":{"text":"%s"}}}\n' "$1"
  echo '{"messageStop":{"stopReason":"end_turn"}}'
  echo '{"metadata":{"usage":{"inputTokens":8,"outputTokens":1},"metrics":{"latencyMs":1}}}'
}

case "$input" in
  *"You classify texts for a test double of a content guardrail"*)
    # The user message is a JSON string: the policies, then the guarded texts after this marker.
    marker='Texts, each between'
    policies="${input%%"$marker"*}"
    case "${input#*"$marker"}" in
      *[Cc]rypto*) detected=true ;;
      *) detected=false ;;
    esac
    # In the escaped policies JSON each topic reads \"name\":\"<name>\".
    q='\"'
    key="${q}name${q}:${q}"
    entries=''
    while case "$policies" in *"$key"*) true ;; *) false ;; esac; do
      policies="${policies#*"$key"}"
      name="${policies%%"$q"*}"
      entries="$entries${entries:+,}{${q}name${q}:${q}$name${q},${q}detected${q}:$detected}"
    done
    answer "{${q}topics${q}:[$entries]}"
    ;;
  *falcon*) answer falcon ;;
  *) answer blue ;;
esac
