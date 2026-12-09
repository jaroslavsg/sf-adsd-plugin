# Metrics: hand edits, token use, status.
new_run_folder
( cd "$RUN" && "$CLI" state init --model test-model >/dev/null && "$CLI" state stage-start build >/dev/null )
hk() { jq -nc --arg cwd "$RUN" '{session_id: "s1", cwd: $cwd, prompt: "go"}' | "$CLI" hook "$1"; }
HE() { jq -r 'select(.type == "hand_edit") | .file' "$RUN/.sf-adsd/log/run.jsonl" | sort | tr "\n" "|"; }
# Claude's turn: files written by tools, by Bash (an org retrieve, left uncommitted) and a commit.
hk prompt
echo "by claude" > "$RUN/claude.txt"
jq -nc --arg cwd "$RUN" '{cwd: $cwd, tool_name: "Write", tool_input: {file_path: ($cwd + "/claude.txt")}}' | "$CLI" hook edit
mkdir -p "$RUN/force-app"; echo "retrieved" > "$RUN/force-app/Retrieved.xml"; echo "bash" > "$RUN/Generated.cls"
git -C "$RUN" add Generated.cls; git -C "$RUN" commit -qm "PRAC-1: generated"
hk stop
check "nothing Claude wrote in its turn is a hand edit" '[[ -z "$(HE)" ]]'
# Between turns the person commits a new file, leaves an untracked one and edits a retrieved file.
echo "by hand" > "$RUN/committed by hand.txt"; git -C "$RUN" add "committed by hand.txt"; git -C "$RUN" commit -qm "hand"
echo "untracked" > "$RUN/untracked.txt"
echo "changed by hand" >> "$RUN/force-app/Retrieved.xml"
hk prompt
check "the person's changes between turns are hand edits" '[[ "$(HE)" == "committed by hand.txt|force-app/Retrieved.xml|untracked.txt|" ]]'
check "hand edits name the stage they happened in" '[[ "$(jq -r "select(.type == \"hand_edit\") | .in_stage" "$RUN/.sf-adsd/log/run.jsonl" | sort -u)" == build ]]'
hk stop; ( cd "$RUN" && "$CLI" state stage-start design >/dev/null ); hk prompt; hk stop
check "uncommitted files are not counted again in a later stage" '[[ "$(HE)" == "committed by hand.txt|force-app/Retrieved.xml|untracked.txt|" ]]'
check "run state is never a hand edit" '! grep -q "\.sf-adsd" <<<"$(HE)"'
echo "edited while Claude Code was closed" >> "$RUN/claude.txt"
jq -nc --arg cwd "$RUN" '{session_id: "s2", source: "startup", cwd: $cwd}' | "$CLI" hook session-start >/dev/null
check "session start counts edits made while Claude Code was closed" 'grep -q "|claude.txt|" <<<"|$(HE)"'

T="$FIXTURES/transcripts/s1.jsonl"
jq -nc --arg cwd "$RUN" --arg t "$T" '{session_id: "s1", transcript_path: $t, cwd: $cwd, prompt: "go"}' | "$CLI" hook prompt
jq -nc --arg cwd "$RUN" --arg t "$T" '{session_id: "s1", transcript_path: $t, cwd: $cwd, prompt: "again"}' | "$CLI" hook prompt
jq -nc --arg cwd "$RUN" '{session_id: "s9", transcript_path: "/nowhere/s9.jsonl", cwd: $cwd, prompt: "x"}' | "$CLI" hook prompt
run /dev/null bash -c 'cd "$1" && "$2" tokens' _ "$RUN" "$CLI"
expect "tokens reports a missing transcript without failing" 0 "missing: /nowhere/s9.jsonl"
TOK="$RUN/.sf-adsd/log/tokens.json"
check "tokens count a repeated message once" '[[ "$(jq -c ".models[\"model-main\"]" "$TOK")" == "{\"input_tokens\":15,\"output_tokens\":150,\"cache_creation_input_tokens\":1000,\"cache_read_input_tokens\":2000}" ]]'
check "tokens include subagent transcripts" '[[ "$(jq -r ".models[\"model-sub\"].output_tokens" "$TOK")" == 7 ]]'
check "tokens give a total" '[[ "$(jq -r .total.output_tokens "$TOK")" == 157 ]]'

( cd "$RUN"
  "$CLI" state await gate; jq -nc --arg cwd "$RUN" '{cwd: $cwd, prompt: "split story 2"}' | "$CLI" hook prompt
  "$CLI" state gate 1 changes "split story 2"
  "$CLI" state await gate; jq -nc --arg cwd "$RUN" '{cwd: $cwd, prompt: "ok"}' | "$CLI" hook prompt
  "$CLI" state gate 1 approve ""
  "$CLI" state event deploy_failed '{"story":"PRAC-1"}'
  for r in pass pass pass fail needs-person; do "$CLI" state event ac_result "{\"story\":\"PRAC-1\",\"result\":\"$r\"}"; done
  "$CLI" state event defect '{"key":"PRAC-9","severity":"high"}'
  "$CLI" state event tests '{"outcome":"Passed","coverage":"87%","existing_tests_pass":true}'
  "$CLI" state stage-end build done ) >/dev/null
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status shows the model and plugin version" 0 "plugin 0.1.0, model test-model"
expect "status counts human messages by kind" 0 "steering: 6"
expect "status counts gate messages" 0 "gate: 2"
expect "status counts gate rounds" 0 "Gate rounds: gate1=2 gate2=0 gate3=0"
expect "status counts failed deploys" 0 "Failed deploys: 1"
expect "status counts hand edits" 0 "Hand edits: 4"
expect "status sums AC results" 0 "AC: pass 3, fail 1, needs-person 1"
expect "status lists defects by severity" 0 "Defects: high 1"
expect "status shows the last test run" 0 "Tests: Passed, coverage 87%, existing tests pass: true"
expect "status shows the stage times" 0 "build"
expect "status shows token totals" 0 "output 157"
