# sf-adsd hook: entry points for the plugin's hooks. Each reads the hook input JSON on stdin,
# acts only inside a run folder (resolved from the input's cwd), and always exits 0.

# hook_context <input>: sets RUN_DIR, STATE_FILE, LOG_DIR from the input's cwd; returns 1 outside a run folder.
hook_context() {
  local cwd
  cwd="$(jq -r '.cwd // empty' <<<"$1" 2>/dev/null)" || return 1
  [[ -n "$cwd" ]] || cwd="$PWD"
  RUN_DIR="$(run_folder "$cwd")" || return 1
  STATE_FILE="$RUN_DIR/.sf-adsd/state.json"
  LOG_DIR="$RUN_DIR/.sf-adsd/log"
}

# prompt_kind <prompt>: "agent" for messages the harness writes into the session (a subagent's
# hand-back, a background task's notice), "shell" for a shell command the person ran with "!",
# "command" for a slash command, and "" for words the person typed.
prompt_kind() {
  case "$1" in
    "<agent-message"*|"<~agent-message"*|"<task-notification"*|"<side-sessions-event"*|"<ci-monitor-event"*) echo agent ;;
    "<bash-input>"*|"<bash-stdout>"*|"<bash-stderr>"*) echo shell ;;
    /*) echo command ;;
    *) echo "" ;;
  esac
}

hook_prompt() {
  local input="$1" prompt kind pending stage
  prompt="$(jq -r '.prompt // empty' <<<"$input")"
  pending="$(jq -r '.pending.kind // empty' "$STATE_FILE" 2>/dev/null)"
  stage="$(current_stage)"
  kind="$(prompt_kind "$prompt")"
  # Only the person's own words answer a pending gate or question.
  if [[ -z "$kind" ]]; then
    case "$pending" in gate) kind=gate ;; question) kind=answer ;; *) kind=steering ;; esac
    [[ -n "$pending" ]] && json_update "$STATE_FILE" '.pending = null'
  fi
  ensure_state_dir
  # A subagent's hand-back ends Claude's work, not the person's: what changed since the last snapshot
  # was written by that subagent, so the snapshot is renewed without counting hand edits.
  if [[ "$kind" == agent ]]; then snapshot_take; else hand_edits_detect; fi
  append_jsonl "$LOG_DIR/prompts.jsonl" "$(jq -c --arg ts "$(now_utc)" --arg stage "$stage" --arg kind "$kind" \
    '{ts: $ts, session_id, prompt_id, transcript_path, stage: $stage, kind: $kind, prompt}' <<<"$input")"
}

hook_edit() {
  local input="$1" file
  file="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input")"
  [[ -n "$file" ]] || return 0
  if [[ "$file" != "$RUN_DIR"/* && -d "$(dirname "$file")" ]]; then   # e.g. /tmp/... given for /private/tmp/...
    file="$(cd "$(dirname "$file")" && pwd -P)/$(basename "$file")"
  fi
  case "$file" in "$RUN_DIR"/*) file="${file#"$RUN_DIR"/}" ;; esac
  ensure_state_dir
  append_jsonl "$LOG_DIR/edits.jsonl" "$(jq -nc --arg ts "$(now_utc)" --arg stage "$(current_stage)" \
    --arg tool "$(jq -r '.tool_name // empty' <<<"$input")" --arg file "$file" '{ts: $ts, stage: $stage, tool: $tool, file: $file}')"
}

hook_session_start() {
  local cli="$SF_ADSD_HOME/scripts/sf-adsd" msg
  ensure_state_dir
  [[ -f "$STATE_FILE" ]] && hand_edits_detect
  # Put the CLI on PATH for Claude's Bash commands in this session, so skills can call plain sf-adsd.
  # PATH lines of other sf-adsd versions are removed and this one comes last, so it is first on PATH.
  if [[ -n "${CLAUDE_ENV_FILE:-}" ]]; then
    local line other; line="$(printf 'export PATH=%q:"$PATH"' "$SF_ADSD_HOME/scripts")"
    other='^export PATH=.*/sf-adsd/.*/scripts([:"'"'"']|$)'
    if [[ -f "$CLAUDE_ENV_FILE" ]] && grep -vxF -- "$line" "$CLAUDE_ENV_FILE" | grep -qE -- "$other"; then
      { grep -vxF -- "$line" "$CLAUDE_ENV_FILE" | grep -vE -- "$other"; printf '%s\n' "$line"; } > "$CLAUDE_ENV_FILE.tmp.$$" \
        && cat "$CLAUDE_ENV_FILE.tmp.$$" > "$CLAUDE_ENV_FILE"
      rm -f "$CLAUDE_ENV_FILE.tmp.$$"
    elif ! grep -qxF -- "$line" "$CLAUDE_ENV_FILE" 2>/dev/null; then
      printf '%s\n' "$line" >> "$CLAUDE_ENV_FILE"
    fi
  fi
  printf '%s\n' "$cli" > "$RUN_DIR/.sf-adsd/cli-path"
  if [[ -f "$STATE_FILE" && "$(current_stage)" == done ]]; then
    msg="sf-adsd run folder. The last run ($(jq -r '.run_id // "?"' "$STATE_FILE")) is finished. Start a new one with /sf-adsd:deliver <business request>; its notes are archived first. sf-adsd CLI: $cli"
  elif [[ -f "$STATE_FILE" ]]; then
    msg="sf-adsd run folder. Current stage: $(current_stage). Resume with /sf-adsd:deliver. sf-adsd CLI: $cli"
  else
    msg="sf-adsd run folder. No run yet. Start with /sf-adsd:deliver <business request>. sf-adsd CLI: $cli"
  fi
  jq -nc --arg m "$msg" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $m}}'
}

hook_main() {
  local name="${1:-}" input
  input="$(cat)"
  jq -e . <<<"$input" >/dev/null 2>&1 || exit 0
  hook_context "$input" || exit 0
  case "$name" in
    prompt) hook_prompt "$input" ;;
    edit) hook_edit "$input" ;;
    stop) snapshot_take ;;
    session-start) hook_session_start ;;
  esac 2>/dev/null
  exit 0
}
