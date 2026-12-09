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

hook_prompt() {
  local input="$1" prompt kind pending stage
  prompt="$(jq -r '.prompt // empty' <<<"$input")"
  pending="$(jq -r '.pending.kind // empty' "$STATE_FILE" 2>/dev/null)"
  stage="$(current_stage)"
  if [[ "$prompt" == /* ]]; then kind=command
  else
    case "$pending" in gate) kind=gate ;; question) kind=answer ;; *) kind=steering ;; esac
    [[ -n "$pending" ]] && json_update "$STATE_FILE" '.pending = null'
  fi
  ensure_state_dir
  hand_edits_detect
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
  if [[ -n "${CLAUDE_ENV_FILE:-}" ]]; then
    local line; line="$(printf 'export PATH=%q:"$PATH"' "$SF_ADSD_HOME/scripts")"
    grep -qxF -- "$line" "$CLAUDE_ENV_FILE" 2>/dev/null || printf '%s\n' "$line" >> "$CLAUDE_ENV_FILE"
  fi
  printf '%s\n' "$cli" > "$RUN_DIR/.sf-adsd/cli-path"
  if [[ -f "$STATE_FILE" ]]; then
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
