# Hand edits, sf-adsd tokens and sf-adsd status: the run's metrics, from state.json and the logs.

# Hand edits are files changed outside Claude's work: between Claude's turns, by the person. The Stop
# hook writes a snapshot of the working tree when Claude's turn ends, and a subagent's hand-back
# renews it (what changed meanwhile is that subagent's work). The person's next message (or a session
# start) compares the tree with the snapshot and logs each changed file once per stage as a hand_edit
# event. Whatever Claude or its subagents write, by any tool, is not counted, with one gap: a
# background subagent's change that lands while the person is typing counts when they send.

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
# subagent transcripts. Counts each API message once (a message is written once per content block),
# and only messages from the run's start on. Splits the use by stage, by agent and by tool result,
# with approximate price weights to rank what costs the most. Writes .sf-adsd/log/tokens.json.
tokens_main() {
  require_run_folder; require_state
  local files=() missing=() t s meta name who='{}' n
  while IFS= read -r t; do
    [[ -n "$t" ]] || continue
    if [[ -f "$t" ]]; then
      files+=("$t")
      for s in "${t%.jsonl}"/subagents/*.jsonl; do
        [[ -f "$s" ]] || continue
        files+=("$s"); meta="${s%.jsonl}.meta.json"; name="$(basename "$s" .jsonl)"
        who="$(jq -c --arg f "$s" --arg n "$name" --slurpfile m <(jq -c . "$meta" 2>/dev/null || echo '{}') \
          '.[$f] = "\($m[0].agentType // "agent") (\($m[0].description // $n))"' <<<"$who")"
      done
    else
      missing+=("$t"); echo "missing: $t"
    fi
  done < <(jq -r '.transcript_path // empty' "$LOG_DIR/prompts.jsonl" 2>/dev/null | sort -u)
  n=${#files[@]}
  [[ $n -gt 0 ]] || files=(/dev/null)
  local missing_json='[]'
  [[ ${#missing[@]} -gt 0 ]] && missing_json="$(printf '%s\n' "${missing[@]}" | jq -R . | jq -s .)"
  # One pass over all transcripts: usage rows of assistant messages and the size of each tool result,
  # named after the tool_use it answers.
  jq -nR --argjson who "$who" --argjson missing "$missing_json" --arg n "$n" --slurpfile state "$STATE_FILE" "$JQ_TOKENS" \
    "${files[@]}" > "$LOG_DIR/tokens.json.tmp" && mv "$LOG_DIR/tokens.json.tmp" "$LOG_DIR/tokens.json"
  jq -r "$JQ_TOKENS_REPORT" "$LOG_DIR/tokens.json"
}

# jq: tokens.json from the raw transcript lines (jq -nR, files as arguments).
JQ_TOKENS='
  def ts0: if type == "string" then sub("\\.[0-9]+"; "") else "" end;   # 11:28:40.123Z -> 11:28:40Z
  def toolname: .name as $n | (.input // {}) as $i
    | if $n == "Bash" then "Bash: " + ($i.description // "" | tostring | .[0:60])
      elif $n == "Skill" then "Skill: " + ($i.skill | tostring)
      elif ($n | test("(executeRead|executeWrite)$")) then ($n | split("__") | last) + ": " + ($i.name | tostring)
      elif $n == "Read" then "Read: " + ($i.file_path | tostring | split("/") | last)
      else $n end;
  def clen: if type == "string" then length
    elif type == "array" then map(if type == "object" and .type == "text" then (.text // "" | tostring | length) else (tojson | length) end) | add // 0
    elif . == null then 0 else (tojson | length) end;
  def urow: (.cache_creation // {}) as $c | ($c.ephemeral_1h_input_tokens // 0) as $w1
    | {i: (.input_tokens // 0), o: (.output_tokens // 0), cr: (.cache_read_input_tokens // 0),
       cc: (.cache_creation_input_tokens // 0), w1: $w1,
       w5: ($c.ephemeral_5m_input_tokens // ((.cache_creation_input_tokens // 0) - $w1))};
  def weighted: .i * 1 + .cr * 0.1 + .w5 * 1.25 + .w1 * 2 + .o * 5;
  def sums: {input_tokens: (map(.i) | add // 0), output_tokens: (map(.o) | add // 0),
             cache_creation_input_tokens: (map(.cc) | add // 0), cache_read_input_tokens: (map(.cr) | add // 0)};
  def table($k): group_by(.[$k]) | map({name: .[0][$k], calls: length, input: (map(.i) | add),
      output: (map(.o) | add), cache_write: (map(.w5 + .w1) | add), cache_write_5m: (map(.w5) | add),
      cache_write_1h: (map(.w1) | add), cache_read: (map(.cr) | add), weighted: (map(weighted) | add | round)})
    | sort_by(-.weighted);
  ($state[0].started_at | ts0) as $start
  | ($state[0].stages.done.started_at // null | ts0) as $end
  | ($state[0].stages // {} | to_entries | map({name: .key, s: (.value.started_at | ts0), e: (.value.ended_at | ts0)})
     | map(select(.s != ""))) as $stages
  | reduce (inputs as $l | input_filename as $f | ($l | fromjson? | select(type == "object")) | {f: $f, r: .}) as $x
      ({seen: {}, names: {}, calls: [], results: []};
       $x.r as $r | ($r.timestamp | ts0) as $ts | ($who[$x.f] // "main session") as $w
       | ($r.message.content // null | if type == "array" then . else [] end) as $content
       | if $r.type == "assistant" then
           reduce ($content[] | select(type == "object" and .type == "tool_use")) as $c (.; .names[$c.id // ""] = ($c | toolname))
           | ($r.message.id // null) as $id
           | if ($r.message.usage | type) == "object" and $ts >= $start and ($end == "" or $ts <= $end) and ($id == null or .seen[$id] == null) then
               (if $id != null then .seen[$id] = true else . end)
               | .calls += [{who: $w, ts: $ts, model: ($r.message.model // "unknown")} + ($r.message.usage | urow)]
             else . end
         elif $r.type == "user" and $ts >= $start and ($end == "" or $ts <= $end) then
           reduce ($content[] | select(type == "object" and .type == "tool_result")) as $c (.;
             .results += [{tool: (.names[$c.tool_use_id // ""] // "?"), agent: $w, chars: ($c.content | clen)}])
         else . end)
  | .calls as $calls | .results as $results
  | def stage_of($t): [$stages[] | select($t >= .s and (.e == "" or $t <= .e))]
      | if length == 0 then "between stages" else (max_by(.s) | .name) end;
  ($calls | map(. + {stage: stage_of(.ts)})) as $calls
  | {models: ($calls | group_by(.model) | map({key: .[0].model, value: sums}) | from_entries),
     total: ($calls | sums), transcripts: ($n | tonumber), missing: $missing,
     counted_from: $state[0].started_at,
     counted_to: ($state[0].stages.done.started_at // null),
     weights: {input: 1, cache_read: 0.1, cache_write_5m: 1.25, cache_write_1h: 2, output: 5},
     weighted: ($calls | map(weighted) | add // 0 | round),
     by_stage: ($calls | table("stage")),
     by_agent: ($calls | table("who")),
     agent_startup: ($calls | group_by(.who) | map(min_by(.ts) | {name: .who, first_call_cache_write: (.w5 + .w1)})
       | sort_by(-.first_call_cache_write)),
     tool_results_by_tool: ($results | map(. + {approx_tokens: (.chars / 4 | floor),
         key: (if (.tool | startswith("Bash")) then "Bash" else .tool end)})
       | group_by(.key) | map({tool: .[0].key, count: length, approx_tokens: (map(.approx_tokens) | add)})
       | sort_by(-.approx_tokens)),
     largest_tool_results: ($results | sort_by(-.chars) | .[0:8] | map(. + {approx_tokens: (.chars / 4 | floor)}))}'

# jq: the readable report of tokens.json.
JQ_TOKENS_REPORT='
  def commas: if . >= 1000 then ((. / 1000 | floor) | commas) + "," + ((. % 1000) | tostring | ("00" + .)[-3:]) else tostring end;
  def lpad($n): tostring | (" " * ([$n - length, 0] | max)) + .;
  def rpad($n): tostring | .[0:$n] | . + (" " * ([$n - length, 0] | max));
  def row: "  \(.name | rpad(58)) calls \(.calls | lpad(4))  output \(.output | commas | lpad(9))  cache write \(.cache_write | commas | lpad(11))  cache read \(.cache_read | commas | lpad(13))  weighted \(.weighted | commas | lpad(11))";
  (.models | to_entries[] | "\(.key): input \(.value.input_tokens), output \(.value.output_tokens), cache write \(.value.cache_creation_input_tokens), cache read \(.value.cache_read_input_tokens)"),
  "Total: input \(.total.input_tokens), output \(.total.output_tokens), cache write \(.total.cache_creation_input_tokens), cache read \(.total.cache_read_input_tokens) (\(.transcripts) transcripts)",
  "Counted from the run start \(.counted_from)\(if .counted_to then " to the end of the run \(.counted_to)" else "" end). Weighted tokens: \(.weighted | commas) (approximate weights, only to rank what costs most: input 1, cache read 0.1, cache write 1.25 (5 min) or 2 (1 h), output 5)",
  "By stage:", (.by_stage[] | row),
  "By agent:", (.by_agent[] | row),
  "Agent start-up (cache write on its first call):",
  (.agent_startup[] | "  \(.name | rpad(58)) \(.first_call_cache_write | commas | lpad(11))"),
  "Tool results by tool (approx tokens = chars/4):",
  (.tool_results_by_tool[0:12][] | "  \(.tool | rpad(58)) x\(.count | tostring | rpad(4)) ~\(.approx_tokens | commas | lpad(9))"),
  "Largest tool results:",
  (.largest_tool_results[] | "  ~\(.approx_tokens | commas | lpad(9))  \(.tool | rpad(58)) \(.agent)")'

# jq: prompt_kind, the same rule as the prompt hook's prompt_kind; null for the person's own words.
JQ_PROMPT_KIND='
  def prompt_kind(p):
    if (p | test("^<(~?agent-message|task-notification|side-sessions-event|ci-monitor-event)")) then "agent"
    elif (p | test("^<bash-(input|stdout|stderr)>")) then "shell"
    else null end;'

# jq: dropped, the stories dropped at a gate (story_dropped events), each once.
JQ_DROPPED='
  def dropped: [.[] | select(.type == "story_dropped") | .story] | unique;'

# jq: ac_latest, the latest ac_result for each criterion (a re-check after a bug fix replaces the first
# result). Events without an "ac" id are each kept. Criteria of dropped stories are left out.
JQ_AC_LATEST="$JQ_DROPPED"'
  def ac_latest:
    dropped as $d
    | map(select(.type == "ac_result" and (.story as $s | $d | any(. == $s) | not)))
    | reduce to_entries[] as $e ({}; .[if ($e.value.ac // "") != "" then "\($e.value.story)|\($e.value.ac)" else "#\($e.key)" end] = $e.value)
    | [.[]];'

# ac_main: acceptance-criteria counts from the run log's ac_result events, never from an agent's prose.
ac_main() {
  require_run_folder; require_state
  local log="$LOG_DIR/run.jsonl"
  [[ -f "$log" ]] || : > "$log"
  jq -rs "$JQ_AC_LATEST"'
    ac_latest as $ac
    | "pass \($ac | map(select(.result == "pass")) | length), fail \($ac | map(select(.result == "fail")) | length), needs-person \($ac | map(select(.result == "needs-person")) | length) (\($ac | length) criteria)",
      ($ac[] | select(.result != "pass") | "\(.result): \(.story // "?") \(.ac // "?")"),
      (dropped | if length > 0 then "dropped: \(length) stories (\(join(", ")))" else empty end)' "$log"
}

# test_classes_main [--comma]: Apex test classes (@isTest) added or changed since the build stage
# started, committed or not; one per line, or comma-separated for --tests.
test_classes_main() {
  require_run_folder; require_state
  local sep=$'\n' base f names=()
  [[ "${1:-}" == --comma ]] && sep=,
  base="$(jq -r '.stages.build.base_sha // empty' "$STATE_FILE")"
  [[ -n "$base" ]] || { echo "sf-adsd: the build stage has not started; no run test classes yet" >&2; exit 3; }
  while IFS= read -r f; do
    [[ -n "$f" && -f "$RUN_DIR/$f" ]] || continue
    grep -qi '@istest' "$RUN_DIR/$f" && names+=("$(basename "$f" .cls)")
  done < <({ git -C "$RUN_DIR" -c core.quotePath=false diff --name-only --diff-filter=AMR "$base" -- '*.cls'
             git -C "$RUN_DIR" -c core.quotePath=false ls-files --others --exclude-standard -- '*.cls'; } 2>/dev/null | sort -u)
  [[ ${#names[@]} -gt 0 ]] || return 0
  (IFS="$sep"; printf '%s\n' "${names[*]}")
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
  # The kind is worked out again from the text, so logs written before 0.2.0 (which counted subagent
  # hand-backs as steering) report correctly too.
  jq -rs "$JQ_PROMPT_KIND"'
    map(.kind = (prompt_kind(.prompt // "") // .kind))
    | (map(select(.kind != "agent"))) as $human
    | "Human messages: " + (if ($human | length) == 0 then "none" else ($human | group_by(.kind) | map("\(.[0].kind): \(length)") | join(", ")) end),
      "Subagent hand-backs (not counted as human messages): \(map(select(.kind == "agent")) | length)"' "$prompts"
  jq -rs --slurpfile state "$STATE_FILE" "$JQ_AC_LATEST"'
    def count(t): map(select(.type == t)) | length;
    def names: if length == 0 then "all pass" else "failing: " + join(", ") end;
    . as $all
    | "Questions asked by Claude: \(count("question"))",
      "Gate rounds: " + ([1,2,3,4,5] | map(. as $g | "gate\($g)=\($all | map(select(.type == "gate" and .gate == $g)) | length)") | join(" ")),
      "Failed deploys: \(count("deploy_failed"))",
      "Hand edits (files changed outside Claude'"'"'s work): \(map(select(.type == "hand_edit")) | unique_by([.file, .in_stage]) | length)",
      ( ac_latest as $ac
        | "AC (latest result per criterion): pass \($ac | map(select(.result == "pass")) | length), fail \($ac | map(select(.result == "fail")) | length), needs-person \($ac | map(select(.result == "needs-person")) | length)"),
      "Defects: " + (map(select(.type == "defect")) | if length == 0 then "none" else (group_by(.severity) | map("\(.[0].severity) \(length)") | join(", ")) end),
      "Tests: " + (map(select(.type == "tests")) | if length == 0 then "not run" else (last
        | if has("failed_run") or has("failed_existing") then
            "\(.outcome), coverage \(.coverage); this run'"'"'s tests: \((.failed_run // []) | names)\(if .run_tests then " (\(.run_tests))" else "" end); tests from before the run: \((.failed_existing // []) | names)"
            + (if (.outcome | ascii_downcase) != "passed" and ((.failed_run // []) | length) == 0 then " (only older tests fail)" else "" end)
          else "\(.outcome), coverage \(.coverage), existing tests pass: \(.existing_tests_pass)" end) end),
      "Release test level: " + ($state[0].release_tests // null | if . == null then "RunLocalTests (default)" else "\(.level)\(if (.tests // []) | length > 0 then " (\(.tests | join(", ")))" elif .level == "RunSpecifiedTests" then " (the run'"'"'s own test classes)" else "" end)\(if (.reason // "") != "" then ": \(.reason)" else "" end)" end),
      "Deploy check: " + (map(select(.type == "deploy_check")) | if length == 0 then "not run" else (last | "\(.outcome) on \(.org)\(if .test_level then ", \(.test_level)" else "" end)\(if .clean_org == false then " (not a clean-org check)" else "" end)") end),
      "PRs opened: \(map(select(.type == "pr") | .branch) | unique | length)",
      "Dropped stories: " + (dropped | if length == 0 then "none" else join(", ") end),
      (map(select(.type == "deploy" and .purpose == "sync")) as $sync
        | "Sync deploys after merges: \($sync | length) (failed \($sync | map(select(.outcome != "Succeeded")) | length))"),
      "Jira history: " + (map(select(.type == "jira_history")) | if length == 0 then "not recorded" else (last
        | "\(.done) done issues read, \(.traced) customizations traced to issues, overlaps: \(if (.overlaps // []) | length == 0 then "none" else (.overlaps | join(", ")) end)") end)' "$log"
  if [[ -f "$LOG_DIR/tokens.json" ]]; then
    jq -r '"Claude tokens: input \(.total.input_tokens), output \(.total.output_tokens), cache write \(.total.cache_creation_input_tokens), cache read \(.total.cache_read_input_tokens)"' "$LOG_DIR/tokens.json"
  else
    echo "Claude tokens: not counted yet (run: sf-adsd tokens)"
  fi
}
