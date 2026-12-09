# sf-adsd hand-edits | tokens | status: the run's metrics, from state.json and the logs.

# hand_edits_main <stage>: files changed since the stage's base commit (committed, staged, unstaged,
# untracked) that Claude did not write; logs each once as a hand_edit event.
hand_edits_main() {
  require_run_folder; require_state
  local stage="${1:?Usage: sf-adsd hand-edits <stage>}" base claude seen f found=0
  valid_stage "$stage"
  base="$(jq -r --arg s "$stage" '.stages[$s].base_sha // empty' "$STATE_FILE")"
  [[ -n "$base" ]] || { echo "Stage $stage has not started" >&2; exit 2; }
  claude="$(jq -r '.file' "$LOG_DIR/edits.jsonl" 2>/dev/null | sort -u)"
  seen="$(jq -r --arg s "$stage" 'select(.type == "hand_edit" and .in_stage == $s) | .file' "$LOG_DIR/run.jsonl" 2>/dev/null)"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    case "$f" in .sf-adsd/*) continue ;; esac
    grep -qxF -- "$f" <<<"$claude" && continue
    echo "$f"; found=$((found + 1))
    grep -qxF -- "$f" <<<"$seen" || log_event hand_edit "$(jq -nc --arg f "$f" --arg s "$stage" '{file: $f, in_stage: $s}')"
  done < <( { git -C "$RUN_DIR" -c core.quotePath=false diff --name-only "$base"
              git -C "$RUN_DIR" -c core.quotePath=false ls-files --others --exclude-standard; } | sort -u )
  [[ $found -gt 0 ]] || echo "No hand edits in $stage"
}

# tokens_main: Claude's own token use, from the session transcripts named in prompts.jsonl and their
# subagent transcripts. Each API message counts once (a message is written once per content block).
tokens_main() {
  require_run_folder; require_state
  local files=() missing=() t s
  while IFS= read -r t; do
    [[ -n "$t" ]] || continue
    if [[ -f "$t" ]]; then
      files+=("$t")
      for s in "${t%.jsonl}"/subagents/*.jsonl; do [[ -f "$s" ]] && files+=("$s"); done
    else
      missing+=("$t"); echo "missing: $t"
    fi
  done < <(jq -r '.transcript_path // empty' "$LOG_DIR/prompts.jsonl" 2>/dev/null | sort -u)
  local usage='[]'
  if [[ ${#files[@]} -gt 0 ]]; then
    usage="$(cat "${files[@]}" | jq -R 'fromjson? | select(.type == "assistant" and .message.usage != null)
      | {id: .message.id, model: (.message.model // "unknown"), u: .message.usage}' | jq -s 'unique_by(.id)')"
  fi
  local missing_json='[]'
  [[ ${#missing[@]} -gt 0 ]] && missing_json="$(printf '%s\n' "${missing[@]}" | jq -R . | jq -s .)"
  jq -n --argjson rows "$usage" --argjson missing "$missing_json" --arg n "${#files[@]}" '
    def sums: {input_tokens: (map(.u.input_tokens // 0) | add // 0),
               output_tokens: (map(.u.output_tokens // 0) | add // 0),
               cache_creation_input_tokens: (map(.u.cache_creation_input_tokens // 0) | add // 0),
               cache_read_input_tokens: (map(.u.cache_read_input_tokens // 0) | add // 0)};
    {models: ($rows | group_by(.model) | map({key: .[0].model, value: sums}) | from_entries),
     total: ($rows | sums), transcripts: ($n | tonumber), missing: $missing}' > "$LOG_DIR/tokens.json"
  jq -r '(.models | to_entries[] | "\(.key): input \(.value.input_tokens), output \(.value.output_tokens), cache write \(.value.cache_creation_input_tokens), cache read \(.value.cache_read_input_tokens)"),
         "Total: input \(.total.input_tokens), output \(.total.output_tokens), cache write \(.total.cache_creation_input_tokens), cache read \(.total.cache_read_input_tokens) (\(.transcripts) transcripts)"' "$LOG_DIR/tokens.json"
}

status_main() {
  require_run_folder; require_state
  local log="$LOG_DIR/run.jsonl" prompts="$LOG_DIR/prompts.jsonl"
  [[ -f "$log" ]] || : > "$log"
  [[ -f "$prompts" ]] || : > "$prompts"
  jq -r '"Run \(.run_id): plugin \(.plugin_version), model \(.model), started \(.started_at), now at \(.stage)",
    "Stages:",
    (.stages | to_entries[] | "  \(.key): \(.value.started_at) to \(.value.ended_at // "running")\(
      if .value.ended_at then ", \(((.value.ended_at | fromdateiso8601) - (.value.started_at | fromdateiso8601)) / 60 | floor) min" else "" end)\(
      if .value.result then " (\(.value.result))" else "" end)")' "$STATE_FILE"
  jq -rs '"Human messages: " + (if length == 0 then "none" else (group_by(.kind) | map("\(.[0].kind): \(length)") | join(", ")) end)' "$prompts"
  jq -rs '
    def count(t): map(select(.type == t)) | length;
    . as $all
    | "Questions asked by Claude: \(count("question"))",
      "Gate rounds: " + ([1,2,3] | map(. as $g | "gate\($g)=\($all | map(select(.type == "gate" and .gate == $g)) | length)") | join(" ")),
      "Failed deploys: \(count("deploy_failed"))",
      "Hand edits: \(map(select(.type == "hand_edit")) | unique_by([.file, .in_stage]) | length)",
      ( map(select(.type == "ac_result")) as $ac
        | "AC: pass \($ac | map(select(.result == "pass")) | length), fail \($ac | map(select(.result == "fail")) | length), needs-person \($ac | map(select(.result == "needs-person")) | length)"),
      "Defects: " + (map(select(.type == "defect")) | if length == 0 then "none" else (group_by(.severity) | map("\(.[0].severity) \(length)") | join(", ")) end),
      "Tests: " + (map(select(.type == "tests")) | if length == 0 then "not run" else (last | "\(.outcome), coverage \(.coverage), existing tests pass: \(.existing_tests_pass)") end),
      "Deploy check: " + (map(select(.type == "deploy_check")) | if length == 0 then "not run" else (last | "\(.outcome) on \(.org)\(if .clean_org == false then " (not a clean-org check)" else "" end)") end),
      "PR: " + (map(select(.type == "pr")) | if length == 0 then "none" else (last | .url) end)' "$log"
  if [[ -f "$LOG_DIR/tokens.json" ]]; then
    jq -r '"Claude tokens: input \(.total.input_tokens), output \(.total.output_tokens), cache write \(.total.cache_creation_input_tokens), cache read \(.total.cache_read_input_tokens)"' "$LOG_DIR/tokens.json"
  else
    echo "Claude tokens: not counted yet (run: sf-adsd tokens)"
  fi
}
