# sf-adsd state: the run's state.json and its event log run.jsonl.

STAGES="setup intake refine gate1 design gate2 build gate3 qa gate4 release gate5 done"

valid_stage() { case " $STAGES " in *" $1 "*) return 0 ;; esac; echo "Unknown stage: $1 (stages: $STAGES)" >&2; exit 2; }

current_stage() { jq -r '.stage // "setup"' "$STATE_FILE" 2>/dev/null || echo setup; }

# log_event <type> [<json-object>]: appends {ts, stage, type, ...object} to run.jsonl.
log_event() {
  local type="$1" extra="${2:-}"
  [[ -n "$extra" ]] || extra='{}'
  append_jsonl "$LOG_DIR/run.jsonl" "$(jq -c --arg ts "$(now_utc)" --arg stage "$(current_stage)" --arg type "$type" \
    '{ts: $ts, stage: $stage, type: $type} + .' <<<"$extra")"
}

require_state() { [[ -f "$STATE_FILE" ]] || { echo "sf-adsd: run not initialised; run: sf-adsd state init --model <id>" >&2; exit 3; }; }

state_init() {
  local model=""
  while [[ $# -gt 0 ]]; do
    case "$1" in --model) model="${2:-}"; shift 2 ;; *) echo "Unknown option: $1" >&2; exit 2 ;; esac
  done
  [[ -n "$model" ]] || { echo "Usage: sf-adsd state init --model <id>" >&2; exit 2; }
  if [[ -f "$STATE_FILE" ]]; then
    echo "Run already initialised ($(jq -r .run_id "$STATE_FILE"), at $(current_stage)). To start a new run, archive this one first: sf-adsd state archive"
    return 0
  fi
  ensure_state_dir
  local claude_md=false plugins='[]'
  [[ -f "$HOME/.claude/CLAUDE.md" ]] && claude_md=true
  if [[ -f "$HOME/.claude/settings.json" ]]; then
    plugins="$(jq -c '[.enabledPlugins // {} | to_entries[] | select(.value == true) | .key]' "$HOME/.claude/settings.json" 2>/dev/null || echo '[]')"
  fi
  jq -n --arg run_id "$(date -u +%Y%m%d-%H%M%S)" --arg version "$(plugin_version)" --arg model "$model" \
    --arg started "$(now_utc)" --argjson claude_md "$claude_md" --argjson plugins "$plugins" \
    '{run_id: $run_id, plugin_version: $version, model: $model, started_at: $started, stage: "setup",
      pending: null, stages: {}, user_config: {claude_md: $claude_md, plugins: $plugins}}' > "$STATE_FILE"
  log_event run_start "$(jq -c '{run_id, plugin_version, model, user_config}' "$STATE_FILE")"
  snapshot_take
  echo "Run initialised ($(jq -r .run_id "$STATE_FILE"))"
}

# state_archive: moves the current run's notes and logs (everything in .sf-adsd/ but archive/ and
# cli-path) to .sf-adsd/archive/<run_id>/, so `state init` can start a new run. Commits, Jira and
# Confluence are left as they are.
state_archive() {
  require_state
  local run_id dest name
  run_id="$(jq -r '.run_id // empty' "$STATE_FILE")"; [[ -n "$run_id" ]] || run_id="unknown-$(date -u +%Y%m%d-%H%M%S)"
  log_event run_archived "$(jq -nc --arg r "$run_id" '{run_id: $r}')"
  dest="$RUN_DIR/.sf-adsd/archive/$run_id"
  [[ -e "$dest" ]] && dest="$dest-$(date -u +%Y%m%d-%H%M%S)"
  mkdir -p "$dest"
  for name in "$RUN_DIR"/.sf-adsd/* "$RUN_DIR"/.sf-adsd/.[!.]*; do
    [[ -e "$name" ]] || continue
    case "$(basename "$name")" in archive|cli-path) continue ;; esac
    mv "$name" "$dest/"
  done
  echo "Archived run $run_id to .sf-adsd/archive/$(basename "$dest")"
}

# state_test_level <RunLocalTests|RunSpecifiedTests> [<Class1,Class2>]: the test level the release's
# deploy check uses, as the person decided at a gate. RunSpecifiedTests without classes means the
# run's own test classes, which the release lists with `sf-adsd test-classes`. The reason may come on stdin.
state_test_level() {
  local level="${1:-}" tests="${2:-}" reason=""; require_state
  case "$level" in
    RunLocalTests) tests="" ;;
    RunSpecifiedTests) ;;
    *) echo "Usage: sf-adsd state test-level <RunLocalTests|RunSpecifiedTests> [<Class1,Class2>] [reason on stdin]" >&2; exit 2 ;;
  esac
  [[ ! -t 0 ]] && reason="$(cat)"
  json_update "$STATE_FILE" '.release_tests = {level: $l, tests: ($t | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(. != ""))),
      reason: $r, decided_at: $at, decided_in: .stage}' \
    --arg l "$level" --arg t "$tests" --arg r "$reason" --arg at "$(now_utc)"
  log_event release_test_level "$(jq -c '.release_tests | {level, tests, reason}' "$STATE_FILE")"
  if [[ "$level" == RunSpecifiedTests && -z "$tests" ]]; then tests="the run's own test classes"; fi
  echo "Release test level: $level${tests:+ ($tests)}"
}

state_stage_start() {
  local stage="${1:?Usage: sf-adsd state stage-start <stage>}"; valid_stage "$stage"; require_state
  local sha; sha="$(git -C "$RUN_DIR" rev-parse HEAD 2>/dev/null || echo "")"
  # A restarted stage (resume, fix round) keeps the commit it first started from: review, docs and
  # hand edits all measure from there.
  json_update "$STATE_FILE" '.stage = $s | .stages[$s] = ((.stages[$s] // {}) + {started_at: $t, ended_at: null, result: null})
    | .stages[$s].base_sha //= $sha' \
    --arg s "$stage" --arg t "$(now_utc)" --arg sha "$sha"
  log_event stage_start "$(jq -nc --arg sha "$sha" '{base_sha: $sha}')"
}

state_stage_end() {
  local stage="${1:?Usage: sf-adsd state stage-end <stage> <done|failed>}" result="${2:-}"; valid_stage "$stage"; require_state
  case "$result" in done|failed) ;; *) echo "Result must be done or failed" >&2; exit 2 ;; esac
  json_update "$STATE_FILE" '.stages[$s] = ((.stages[$s] // {}) + {ended_at: $t, result: $r})' \
    --arg s "$stage" --arg t "$(now_utc)" --arg r "$result"
  log_event stage_end "$(jq -nc --arg s "$stage" --arg r "$result" '{ended: $s, result: $r}')"
}

state_await() {
  local kind="${1:-}" text="${2:-}"; require_state
  case "$kind" in gate|question) ;; *) echo "Usage: sf-adsd state await <gate|question> [<text>, or the text on stdin]" >&2; exit 2 ;; esac
  # Free text from stdin (a quoted heredoc) needs no shell quoting.
  if [[ "$kind" == question && -z "$text" && ! -t 0 ]]; then text="$(cat)"; fi
  json_update "$STATE_FILE" '.pending = {kind: $k, text: $x, at: $t}' --arg k "$kind" --arg x "$text" --arg t "$(now_utc)"
  [[ "$kind" == question ]] && log_event question "$(jq -nc --arg x "$text" '{text: $x}')"
  return 0
}

state_gate() {
  local gate="${1:-}" decision="${2:-}" note="${3:-}"; require_state
  case "$gate" in 1|2|3|4|5) ;; *) echo "Gate must be 1 to 5" >&2; exit 2 ;; esac
  case "$decision" in approve|changes) ;; *) echo "Decision must be approve or changes" >&2; exit 2 ;; esac
  log_event gate "$(jq -nc --argjson g "$gate" --arg d "$decision" --arg n "$note" '{gate: $g, decision: $d, note: $n}')"
}

# state_confluence <space-key> [<parent-page-id>]: the Confluence space the run's pages go to. A call
# with only the key keeps a parent page set earlier.
state_confluence() {
  local space="${1:-}" parent="${2:-}"; require_state
  [[ -n "$space" ]] || { echo "Usage: sf-adsd state confluence <space-key> [<parent-page-id>]" >&2; exit 2; }
  json_update "$STATE_FILE" '.confluence = {space: $s, parent_page_id: (if $p != "" then $p else (.confluence.parent_page_id // null) end)}' \
    --arg s "$space" --arg p "$parent"
  log_event confluence "$(jq -c '.confluence' "$STATE_FILE")"
  parent="$(jq -r '.confluence.parent_page_id // empty' "$STATE_FILE")"
  echo "Confluence space: $space${parent:+, parent page $parent}"
}

state_event() {
  local type="${1:-}" json="${2:-}"; require_state
  [[ -n "$type" ]] || { echo "Usage: sf-adsd state event <type> <json-object>" >&2; exit 2; }
  [[ -n "$json" ]] || json='{}'
  jq -e 'type == "object"' <<<"$json" >/dev/null 2>&1 || { echo "Event data is not a JSON object: $json" >&2; exit 2; }
  log_event "$type" "$json"
}

# state_events: one JSON object per stdin line, each with a "type" (an agent's Result events, as they
# are). All lines are checked before any is logged.
state_events() {
  require_state
  local lines line
  lines="$(grep -v '^[[:space:]]*$' || true)"
  [[ -n "$lines" ]] || return 0
  while IFS= read -r line; do
    jq -e 'type == "object" and (.type | type) == "string" and .type != ""' <<<"$line" >/dev/null 2>&1 \
      || { echo "Event line is not a JSON object with a type (no type): $line" >&2; exit 2; }
  done <<<"$lines"
  while IFS= read -r line; do
    log_event "$(jq -r .type <<<"$line")" "$(jq -c 'del(.type)' <<<"$line")"
  done <<<"$lines"
  echo "Logged $(grep -c . <<<"$lines") events"
}

state_get() { require_state; jq -r "${1:-.} // empty" "$STATE_FILE"; }

state_main() {
  require_run_folder
  local sub="${1:-}"; shift || true
  case "$sub" in
    init) state_init "$@" ;;
    archive) state_archive "$@" ;;
    test-level) state_test_level "$@" ;;
    stage-start) state_stage_start "$@" ;;
    stage-end) state_stage_end "$@" ;;
    await) state_await "$@" ;;
    gate) state_gate "$@" ;;
    confluence) state_confluence "$@" ;;
    event) state_event "$@" ;;
    events) state_events "$@" ;;
    get) state_get "$@" ;;
    *) echo "Usage: sf-adsd state <init|archive|stage-start|stage-end|await|gate|test-level|confluence|event|events|get> ..." >&2; exit 2 ;;
  esac
}
