#!/bin/bash
# PostToolUse hook for developing this plugin (not part of the plugin itself: it runs only when this
# repo is the Claude Code project). After Claude edits or writes a file here, it runs the checks that
# cover that file: a bash 3.2 syntax check for scripts, jq for JSON, the test sections that cover it,
# and `claude plugin validate --strict` for skills, agents, hooks and manifests.
# All pass: one line of context for Claude, exit 0. Any failure: the details on stderr, exit 2, which
# Claude Code hands back to Claude. Written for bash 3.2, like the plugin.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd -P)"

input="$(cat)"
file="$(jq -r '.tool_input.file_path // .tool_response.filePath // empty' <<<"$input" 2>/dev/null)"
[[ -n "$file" && -f "$file" ]] || exit 0
dir="$(cd "$(dirname "$file")" 2>/dev/null && pwd -P)" || exit 0
file="$dir/$(basename "$file")"
case "$file" in "$ROOT"/*) rel="${file#"$ROOT"/}" ;; *) exit 0 ;; esac

problems=""
done_checks=""
problem() { problems="$problems$1"$'\n\n'; }
did() { done_checks="${done_checks:+$done_checks, }$1"; }

syntax() {
  local out
  if out="$(/bin/bash -n "$file" 2>&1)"; then did "bash 3.2 syntax"; else problem "bash 3.2 syntax check failed for $rel:"$'\n'"$out"; fi
}
json() {
  local out
  if out="$(jq empty "$file" 2>&1)"; then did "valid JSON"; else problem "invalid JSON in $rel:"$'\n'"$out"; fi
}

sections=""   # test sections to run; "all" runs the whole suite
validate=0
case "$rel" in
  scripts/sf-adsd|scripts/lib/run.sh|scripts/lib/state.sh) syntax; sections=all ;;
  scripts/lib/hooks.sh)     syntax; sections="20-hooks" ;;
  scripts/lib/metrics.sh)   syntax; sections="20-hooks 30-metrics" ;;
  scripts/lib/prs.sh)       syntax; sections="35-prs" ;;
  scripts/lib/preflight.sh) syntax; sections="40-preflight" ;;
  scripts/lib/diagram.sh)   syntax; sections="45-diagram" ;;
  scripts/lib/settings.sh)  syntax; sections="55-settings" ;;
  scripts/lib/*.sh|tests/run-tests.sh|tests/fake-bin/*) syntax; sections=all ;;
  tests/cases/*.sh)         syntax; sections="$(basename "$rel" .sh)" ;;
  tests/fixtures/*)         sections=all ;;
  hooks/hooks.json)         json; sections="20-hooks 70-skills"; validate=1 ;;
  .claude-plugin/*.json)    json; validate=1 ;;
  templates/run-folder/*)   case "$rel" in *.json) json ;; esac; sections="50-templates 55-settings 60-agents" ;;
  templates/*)              sections="60-agents" ;;
  agents/*)                 sections="60-agents 70-skills"; validate=1 ;;
  skills/*)                 sections="60-agents 70-skills"; validate=1 ;;
  .claude/hooks/*.sh)       syntax ;;
  *.json)                   json ;;
  *)                        exit 0 ;;
esac

# A syntax error makes the tests fail in confusing ways: report it alone.
if [[ -z "$problems" && -n "$sections" ]]; then
  for s in $sections; do
    glob="$s"; [[ "$s" == all ]] && glob='*'
    out="$("$ROOT/tests/run-tests.sh" "$glob" 2>&1)"; rc=$?
    summary="$(tail -n 1 <<<"$out")"
    label="tests $s"
    if [[ $rc == 0 ]]; then
      did "$label: $summary"
    else
      problem "$label: $summary"$'\n'"$(grep -E '^(FAIL|      )' <<<"$out" | head -n 40)"
    fi
  done
fi

if [[ -z "$problems" && $validate == 1 ]] && command -v claude >/dev/null 2>&1; then
  if out="$(claude plugin validate "$ROOT" --strict 2>&1)"; then
    did "plugin validate --strict"
  else
    # Keep the findings that decide the result; the plugin-directory checks after them do not.
    problem "claude plugin validate --strict failed:"$'\n'"$(awk '/^Plugin directory checks/ { skip = 1 } !skip { print } /Validation (passed|failed)/ && skip { print }' <<<"$out")"
  fi
fi

if [[ -n "$problems" ]]; then
  printf 'Checks failed after the change to %s. Fix them before you finish (a failure part-way through a change that spans several files can be expected).\n\n%s' "$rel" "$problems" >&2
  exit 2
fi
[[ -n "$done_checks" ]] || exit 0
jq -nc --arg ctx "sf-adsd checks passed for $rel: $done_checks." \
  '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $ctx}}'
