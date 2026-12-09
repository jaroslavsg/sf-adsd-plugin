# Hand edits, sf-adsd tokens and sf-adsd status: the run's metrics, from state.json and the logs.

# Hand edits are changes the person makes between Claude's turns. The Stop hook writes a snapshot of
# the working tree when Claude's turn ends; the next prompt (or session start) compares the tree with
# it and logs each changed file once per stage as a hand_edit event. Whatever Claude writes during its
# turn, by any tool, is never counted.

# dirty_files: files that differ from HEAD (changed, deleted, untracked), one per line, minus .sf-adsd/.
dirty_files() {
  { git -C "$RUN_DIR" -c core.quotePath=false diff --name-only --relative HEAD 2>/dev/null
    git -C "$RUN_DIR" -c core.quotePath=false ls-files --others --exclude-standard 2>/dev/null
  } | grep -v '^\.sf-adsd/' | sort -u
}

# snapshot_write <file>: line 1 HEAD (or "none"), then "<blob hash or ->TAB<path>" per dirty file.
snapshot_write() {
  local out="$1" f
  dirty_files > "$out.all"; : > "$out.ex"; : > "$out.gone"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    if [[ -f "$RUN_DIR/$f" ]]; then printf '%s\n' "$f" >> "$out.ex"; else printf -- '-\t%s\n' "$f" >> "$out.gone"; fi
  done < "$out.all"
  { git -C "$RUN_DIR" rev-parse HEAD 2>/dev/null || echo none
    [[ -s "$out.ex" ]] && (cd "$RUN_DIR" && git hash-object --stdin-paths < "$out.ex") | paste - "$out.ex"
    cat "$out.gone"; } > "$out.tmp" && mv "$out.tmp" "$out"
  rm -f "$out.all" "$out.ex" "$out.gone"
}

snapshot_take() { [[ -f "$STATE_FILE" ]] || return 0; ensure_state_dir; snapshot_write "$RUN_DIR/.sf-adsd/snapshot"; }

# hand_edits_detect: logs files whose content changed since the last snapshot, then renews it.
hand_edits_detect() {
  local snap="$RUN_DIR/.sf-adsd/snapshot" cur="$RUN_DIR/.sf-adsd/snapshot.now" old_head new_head
  local stage seen f o n committed="$RUN_DIR/.sf-adsd/snapshot.commits"
  [[ -f "$snap" && -f "$STATE_FILE" ]] || { snapshot_take; return 0; }
  snapshot_write "$cur"
  old_head="$(head -1 "$snap")"; new_head="$(head -1 "$cur")"
  : > "$committed"
  if [[ "$old_head" != none && "$old_head" != "$new_head" ]]; then
    git -C "$RUN_DIR" -c core.quotePath=false diff --name-only --relative "$old_head" HEAD > "$committed" 2>/dev/null
  fi
  stage="$(current_stage)"
  seen="$(jq -r --arg s "$stage" 'select(.type == "hand_edit" and .in_stage == $s) | .file' "$LOG_DIR/run.jsonl" 2>/dev/null)"
  # One line per path seen dirty before, dirty now or committed since: path, old blob, new blob
  # ("." where the file matched its commit, resolved below).
  while IFS=$'\t' read -r f o n; do
    case "$f" in .sf-adsd/*|"") continue ;; esac
    [[ "$o" != . ]] || o="$(git -C "$RUN_DIR" rev-parse -q --verify "$old_head:$f" 2>/dev/null || echo -)"
    [[ "$n" != . ]] || n="$(git -C "$RUN_DIR" rev-parse -q --verify "HEAD:$f" 2>/dev/null || echo -)"
    [[ "$o" == "$n" ]] && continue
    grep -qxF -- "$f" <<<"$seen" && continue
    log_event hand_edit "$(jq -nc --arg f "$f" --arg s "$stage" '{file: $f, in_stage: $s}')"
    seen="$seen"$'\n'"$f"
  done < <(awk -F'\t' '
    FILENAME == ARGV[1] { if (FNR > 1) { o[$2] = $1; k[$2] = 1 }; next }
    FILENAME == ARGV[2] { if (FNR > 1) { n[$2] = $1; k[$2] = 1 }; next }
    { k[$0] = 1 }
    END { for (f in k) print f "\t" ((f in o) ? o[f] : ".") "\t" ((f in n) ? n[f] : ".") }' "$snap" "$cur" "$committed")
  mv "$cur" "$snap"; rm -f "$committed"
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
