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
# The fixture's messages are from 2026-01-10; tokens counts only messages from the run start on.
jq '.started_at = "2026-01-10T10:00:00Z"' "$RUN/.sf-adsd/state.json" > "$TMP/st.json" && mv "$TMP/st.json" "$RUN/.sf-adsd/state.json"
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
expect "status shows the model and plugin version" 0 "plugin $(jq -r .version "$PLUGIN/.claude-plugin/plugin.json"), model test-model"
expect "status counts human messages by kind" 0 "steering: 6"
expect "status counts gate messages" 0 "gate: 2"
expect "status counts gate rounds" 0 "Gate rounds: gate1=2 gate2=0 gate3=0 gate4=0 gate5=0"
expect "status counts failed deploys" 0 "Failed deploys: 1"
expect "status counts hand edits" 0 "Hand edits (files changed outside Claude's work): 4"
expect "status sums AC results" 0 "AC (latest result per criterion): pass 3, fail 1, needs-person 1"
expect "status lists defects by severity" 0 "Defects: high 1"
expect "status shows the last test run" 0 "Tests: Passed, coverage 87%, existing tests pass: true"
expect "status shows the stage times" 0 "build"
expect "status shows token totals" 0 "output 157"
expect "status shows the default release test level" 0 "Release test level: RunLocalTests (default)"

# Subagent hand-backs and shell commands are not the person's words.
new_run_folder
( cd "$RUN" && "$CLI" state init --model m >/dev/null && "$CLI" state stage-start build >/dev/null )
P="$RUN/.sf-adsd/log/prompts.jsonl"
say() { jq -nc --arg cwd "$RUN" --arg p "$1" '{session_id: "s1", cwd: $cwd, prompt: $p}' | "$CLI" hook prompt; }
HE() { jq -r 'select(.type == "hand_edit") | .file' "$RUN/.sf-adsd/log/run.jsonl" | sort | tr "\n" "|"; }
say "build it"; hk stop
# A background subagent writes and commits after Claude's turn ended, then hands back.
mkdir -p "$RUN/force-app/objects"; echo "<x/>" > "$RUN/force-app/objects/Loan.xml"
git -C "$RUN" add -A; git -C "$RUN" commit -qm "PRAC-1: loan object"
echo "retrieved, uncommitted" > "$RUN/force-app/objects/Account.xml"
( cd "$RUN" && "$CLI" state await question "Which field?" )
say $'<agent-message from="a123">\n[Subagent hand-back] done'
check "a subagent hand-back is kind agent" '[[ "$(tail -1 "$P" | jq -r .kind)" == agent ]]'
check "a subagent hand-back does not answer a pending question" '[[ "$(jq -r .pending.kind "$RUN/.sf-adsd/state.json")" == question ]]'
check "a subagent's files are not hand edits" '[[ -z "$(HE)" ]]'
say "<bash-input>git status</bash-input>"
check "a shell command is kind shell" '[[ "$(tail -1 "$P" | jq -r .kind)" == shell ]]'
check "a shell command does not answer a pending question" '[[ "$(jq -r .pending.kind "$RUN/.sf-adsd/state.json")" == question ]]'
say "Status__c"
check "the person's reply is still the answer" '[[ "$(tail -1 "$P" | jq -r .kind)" == answer ]]'
hk stop
echo "fixed by hand" >> "$RUN/force-app/objects/Loan.xml"
say "I fixed the label"
check "the person's own change is still a hand edit" '[[ "$(HE)" == "force-app/objects/Loan.xml|" ]]'
# A log written before 0.2.0 filed hand-backs as steering: status works the kind out again.
jq -nc '{kind: "steering", prompt: "<agent-message from=\"old\">\nreport"}' >> "$P"
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status leaves hand-backs out of human messages" 0 "Human messages: answer: 1, shell: 1, steering: 2"
expect "status counts hand-backs apart" 0 "Subagent hand-backs (not counted as human messages): 2"

# AC counts come from the events, the latest result per criterion.
( cd "$RUN" && printf '%s\n' \
    '{"type":"ac_result","story":"PRAC-1","ac":"AC-1","result":"pass"}' \
    '{"type":"ac_result","story":"PRAC-1","ac":"AC-2","result":"fail"}' \
    '{"type":"ac_result","story":"PRAC-2","ac":"AC-1","result":"needs-person"}' \
    '{"type":"ac_result","story":"PRAC-1","ac":"AC-2","result":"pass"}' | "$CLI" state events >/dev/null )
run /dev/null bash -c 'cd "$1" && "$2" ac' _ "$RUN" "$CLI"
expect "ac counts the latest result per criterion" 0 "pass 2, fail 0, needs-person 1 (3 criteria)"
expect "ac lists the criteria that need a person" 0 "needs-person: PRAC-2 AC-1"

# Tests: failures in this run's classes are told apart from older ones.
( cd "$RUN" && "$CLI" state event tests '{"outcome":"Failed","coverage":"56%","run_tests":"9/9","failed_run":[],"failed_existing":["OldControllerTest"]}' >/dev/null )
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status says only older tests fail" 0 "this run's tests: all pass (9/9); tests from before the run: failing: OldControllerTest (only older tests fail)"
( cd "$RUN" && echo "Coral Cloud classes do not compile" | "$CLI" state test-level RunSpecifiedTests "LoanTest, LoanAccessTest" >/dev/null )
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status shows the agreed release test level" 0 "Release test level: RunSpecifiedTests (LoanTest, LoanAccessTest): Coral Cloud classes do not compile"

# test-classes: Apex test classes this run added or changed.
C="$RUN/force-app/main/default/classes"
printf '@isTest\nprivate class LoanTest {}\n' > "$C/LoanTest.cls"; echo "public class Loan {}" > "$C/Loan.cls"
git -C "$RUN" add -A; git -C "$RUN" commit -qm "PRAC-1: classes"
printf '@IsTest\nprivate class LoanAccessTest {}\n' > "$C/LoanAccessTest.cls"
run /dev/null bash -c 'cd "$1" && "$2" test-classes --comma' _ "$RUN" "$CLI"
expect "test-classes lists committed and new test classes" 0 "LoanAccessTest,LoanTest" "Loan,"

# 0.3.0 events: five gates, story PRs, dropped stories, sync deploys, Jira history.
new_run_folder
( cd "$RUN" && "$CLI" state init --model m >/dev/null && "$CLI" state stage-start build >/dev/null )
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status with no 0.3.0 events: PRs" 0 "PRs opened: 0"
expect "status with no 0.3.0 events: dropped" 0 "Dropped stories: none"
expect "status with no 0.3.0 events: sync deploys" 0 "Sync deploys after merges: 0 (failed 0)"
expect "status with no Jira history" 0 "Jira history: not recorded"
( cd "$RUN" && printf '%s\n' \
    '{"type":"gate","gate":4,"decision":"approve"}' \
    '{"type":"gate","gate":5,"decision":"changes"}' \
    '{"type":"gate","gate":5,"decision":"approve"}' \
    '{"type":"pr","story":"PRAC-1","url":"https://example.test/pr/1","branch":"feature/PRAC-1","base":"integration","head_sha":"a1"}' \
    '{"type":"pr","story":"PRAC-1","url":"https://example.test/pr/1","branch":"feature/PRAC-1","base":"integration","head_sha":"a2"}' \
    '{"type":"pr","story":"PRAC-2","url":"https://example.test/pulls/2","branch":"feature/PRAC-2","base":"integration","head_sha":"c3"}' \
    '{"type":"story_dropped","story":"PRAC-3","gate":2}' \
    '{"type":"story_dropped","story":"PRAC-5","gate":3}' \
    '{"type":"story_dropped","story":"PRAC-3","gate":3}' \
    '{"type":"deploy","purpose":"sync","outcome":"Succeeded"}' \
    '{"type":"deploy","purpose":"sync","outcome":"Failed"}' \
    '{"type":"deploy","purpose":"sync","outcome":"SucceededPartial"}' \
    '{"type":"deploy","purpose":"check","outcome":"Failed"}' \
    '{"type":"jira_history","done":12,"traced":4,"overlaps":["PRAC-7","PRAC-8"]}' \
    '{"type":"ac_result","story":"PRAC-1","ac":"AC-1","result":"pass"}' \
    '{"type":"ac_result","story":"PRAC-3","ac":"AC-1","result":"fail"}' \
    '{"type":"ac_result","story":"PRAC-5","ac":"AC-1","result":"needs-person"}' | "$CLI" state events >/dev/null )
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status counts five gates" 0 "Gate rounds: gate1=0 gate2=0 gate3=0 gate4=1 gate5=2"
expect "status counts distinct PR branches" 0 "PRs opened: 2"
expect "status lists dropped stories" 0 "Dropped stories: PRAC-3, PRAC-5"
expect "status counts sync deploys and failures" 0 "Sync deploys after merges: 3 (failed 2)"
expect "status shows Jira history" 0 "Jira history: 12 done issues read, 4 customizations traced to issues, overlaps: PRAC-7, PRAC-8"
expect "status AC line leaves out dropped stories" 0 "AC (latest result per criterion): pass 1, fail 0, needs-person 0"
check "status no longer prints a PR url line" 'out="$(cd "$RUN" && "$CLI" status)"; ! grep -q "^PR: " <<<"$out"'
check "status still prints the other lines in the run folder" 'out="$(cd "$RUN" && "$CLI" status)"; grep -q "^PRs opened: " <<<"$out"'
run /dev/null bash -c 'cd "$1" && "$2" ac' _ "$RUN" "$CLI"
expect "ac leaves out dropped stories" 0 "pass 1, fail 0, needs-person 0 (1 criteria)"
expect "ac names the dropped stories last" 0 "dropped: 2 stories (PRAC-3, PRAC-5)"
( cd "$RUN" && echo '{"type":"jira_history","done":3,"traced":0,"overlaps":[]}' | "$CLI" state events >/dev/null )
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status shows the latest Jira history, overlaps none" 0 "Jira history: 3 done issues read, 0 customizations traced to issues, overlaps: none"

# A dropped story key that is a prefix of another (PRAC-1 vs PRAC-10) must not hide the other's results.
new_run_folder
( cd "$RUN" && "$CLI" state init --model m >/dev/null && printf '%s\n' \
    '{"type":"story_dropped","story":"PRAC-10","gate":2}' \
    '{"type":"ac_result","story":"PRAC-1","ac":"AC-1","result":"fail"}' \
    '{"type":"ac_result","story":"PRAC-10","ac":"AC-1","result":"fail"}' | "$CLI" state events >/dev/null )
run /dev/null bash -c 'cd "$1" && "$2" ac' _ "$RUN" "$CLI"
expect "ac drops only the exact story key" 0 "pass 0, fail 1, needs-person 0 (1 criteria)"
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status AC line drops only the exact story key" 0 "AC (latest result per criterion): pass 0, fail 1, needs-person 0"
