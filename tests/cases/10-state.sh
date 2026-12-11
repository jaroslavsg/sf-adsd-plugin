# Run state: state.json and the run log.
new_run_folder
STATE="$RUN/.sf-adsd/state.json" LOG="$RUN/.sf-adsd/log/run.jsonl"

run /dev/null env HOME="$FIXTURES/home" bash -c 'cd "$1" && "$2" state init --model test-model' _ "$RUN" "$CLI"
expect "init succeeds" 0 "initialised"
check "init records the model" '[[ "$(jq -r .model "$STATE")" == test-model ]]'
check "init records the plugin version" '[[ "$(jq -r .plugin_version "$STATE")" == "$(jq -r .version "$PLUGIN/.claude-plugin/plugin.json")" ]]'
check "init starts at the setup stage" '[[ "$(jq -r .stage "$STATE")" == setup ]]'
check "init lists the enabled user plugins" '[[ "$(jq -c .user_config.plugins "$STATE")" == "[\"x@y\"]" ]]'
check "init records that no user CLAUDE.md exists" '[[ "$(jq -r .user_config.claude_md "$STATE")" == false ]]'
check "init keeps run state out of git" 'grep -qx ".sf-adsd/" "$RUN/.git/info/exclude"'
started="$(jq -r .started_at "$STATE")"

sleep 1
run /dev/null bash -c 'cd "$1" && "$2" state init --model other' _ "$RUN" "$CLI"
expect "init twice is a no-op" 0 "already initialised"
expect "init twice says how to start a new run" 0 "sf-adsd state archive"
check "init twice keeps the first start time" '[[ "$(jq -r .started_at "$STATE")" == "$started" ]]'
check "init twice keeps the first model" '[[ "$(jq -r .model "$STATE")" == test-model ]]'

run /dev/null bash -c 'cd "$1/force-app/main/default" && "$2" state stage-start design' _ "$RUN" "$CLI"
expect "stage-start works from a subfolder" 0 ""
check "stage-start sets the stage" '[[ "$(jq -r .stage "$STATE")" == design ]]'
check "stage-start records the base commit" '[[ "$(jq -r .stages.design.base_sha "$STATE")" =~ ^[0-9a-f]{40}$ ]]'
check "stage-start logs the event" '[[ "$(tail -1 "$LOG" | jq -r "[.type,.stage] | join(\" \")")" == "stage_start design" ]]'

run /dev/null bash -c 'cd "$1" && "$2" state stage-end design done' _ "$RUN" "$CLI"
check "stage-end records the result" '[[ "$(jq -r .stages.design.result "$STATE")" == done ]]'
check "stage-end records the end time" '[[ "$(jq -r .stages.design.ended_at "$STATE")" != null ]]'

run /dev/null bash -c 'cd "$1" && "$2" state await question "Which object holds orders?"' _ "$RUN" "$CLI"
check "await question sets pending" '[[ "$(jq -r .pending.kind "$STATE")" == question ]]'
check "await question logs the question" '[[ "$(tail -1 "$LOG" | jq -r "[.type,.text] | join(\"|\")")" == "question|Which object holds orders?" ]]'

run /dev/null bash -c 'cd "$1" && "$2" state gate 1 changes "split story 2"' _ "$RUN" "$CLI"
check "gate logs the decision" '[[ "$(tail -1 "$LOG" | jq -c "{type,gate,decision,note}")" == "{\"type\":\"gate\",\"gate\":1,\"decision\":\"changes\",\"note\":\"split story 2\"}" ]]'

run /dev/null bash -c 'cd "$1" && "$2" state gate 5 approve' _ "$RUN" "$CLI"
expect "gate 5 is accepted" 0 ""
check "gate 5 logs the decision" '[[ "$(tail -1 "$LOG" | jq -c "{type,gate,decision}")" == "{\"type\":\"gate\",\"gate\":5,\"decision\":\"approve\"}" ]]'
run /dev/null bash -c 'cd "$1" && "$2" state gate 6 approve' _ "$RUN" "$CLI"
expect "gate 6 exits 2" 2 "Gate must be 1 to 5"
run /dev/null bash -c 'cd "$1" && "$2" state stage-start gate4 && "$2" state stage-start gate5' _ "$RUN" "$CLI"
expect "stage-start accepts gate4 and gate5" 0 ""
run /dev/null bash -c 'cd "$1" && "$2" state stage-start gate6' _ "$RUN" "$CLI"
expect "stage-start gate6 exits 2" 2 "Unknown stage"
run /dev/null bash -c 'cd "$1" && "$2" state stage-start design' _ "$RUN" "$CLI"

run /dev/null bash -c 'cd "$1" && "$2" state confluence DOCS 12345' _ "$RUN" "$CLI"
expect "confluence stores space and parent page" 0 "Confluence space: DOCS, parent page 12345"
check "confluence state holds space and parent_page_id" '[[ "$(jq -c .confluence "$STATE")" == "{\"space\":\"DOCS\",\"parent_page_id\":\"12345\"}" ]]'
check "confluence logs the event" '[[ "$(tail -1 "$LOG" | jq -c "{type,space,parent_page_id}")" == "{\"type\":\"confluence\",\"space\":\"DOCS\",\"parent_page_id\":\"12345\"}" ]]'
run /dev/null bash -c 'cd "$1" && "$2" state confluence DOCS' _ "$RUN" "$CLI"
expect "confluence with only the key keeps the parent page" 0 "Confluence space: DOCS, parent page 12345"
check "parent page is kept" '[[ "$(jq -r .confluence.parent_page_id "$STATE")" == 12345 ]]'
run /dev/null bash -c 'cd "$1" && "$2" state get .confluence.space' _ "$RUN" "$CLI"
expect "confluence space reads back" 0 "DOCS"
run /dev/null bash -c 'cd "$1" && "$2" state confluence' _ "$RUN" "$CLI"
expect "confluence without a key exits 2" 2 "Usage"

run /dev/null bash -c 'cd "$1" && "$2" state event ac_result "{\"story\":\"PRAC-2\",\"result\":\"pass\"}"' _ "$RUN" "$CLI"
check "event adds ts, stage and type to the object" '[[ "$(tail -1 "$LOG" | jq -r "[.type,.stage,.story,.result,(.ts|test(\"Z$\"))] | map(tostring) | join(\" \")")" == "ac_result design PRAC-2 pass true" ]]'
run /dev/null bash -c 'cd "$1" && "$2" state event defect "not json"' _ "$RUN" "$CLI"
expect "event with invalid JSON exits 2" 2 "not a JSON object"

run /dev/null bash -c 'cd "$1" && "$2" state get .stage' _ "$RUN" "$CLI"
expect "get prints a value" 0 "design"

run /dev/null bash -c 'cd "$1" && "$2" state stage-start lunch' _ "$RUN" "$CLI"
expect "unknown stage exits 2" 2 "Unknown stage: lunch"

check "every log line is valid JSON with ts and stage" '[[ -s "$LOG" && -z "$(jq -c "select(.ts == null or .stage == null)" "$LOG")" ]]'

run /dev/null bash -c 'cd "$1" && "$2" state get .stage' _ "$TMP" "$CLI"
expect "outside a run folder exits 3" 3 "not in an sf-adsd run folder"

# A stage started again (resume, fix round) keeps the commit it first started from.
new_run_folder
( cd "$RUN" && "$CLI" state init --model m >/dev/null && "$CLI" state stage-start build >/dev/null )
FIRST="$(git -C "$RUN" rev-parse HEAD)"
echo x > "$RUN/story1.txt"; git -C "$RUN" add -A; git -C "$RUN" commit -qm "PRAC-1: story"
( cd "$RUN" && "$CLI" state stage-start build >/dev/null )
check "a restarted stage keeps its first base commit" '[[ "$(jq -r .stages.build.base_sha "$RUN/.sf-adsd/state.json")" == "$FIRST" ]]'

# Agents' events in one call, from stdin; question text from stdin (no shell quoting of free text).
( cd "$RUN" && printf '%s\n' '{"type":"ac_result","story":"PRAC-1","evidence":"it'"'"'s `fine` $(x)"}' '' '{"type":"defect","key":"PRAC-9"}' | "$CLI" state events >/dev/null )
check "state events logs one event per line" '[[ "$(jq -r "select(.type==\"ac_result\" or .type==\"defect\") | .type" "$RUN/.sf-adsd/log/run.jsonl" | tr "\n" " ")" == "ac_result defect " ]]'
check "state events keeps the text exactly" '[[ "$(jq -r "select(.type==\"ac_result\") | .evidence" "$RUN/.sf-adsd/log/run.jsonl")" == "it'"'"'s \`fine\` \$(x)" ]]'
run /dev/null bash -c 'cd "$1" && printf "{\"story\":1}\n" | "$2" state events' _ "$RUN" "$CLI"
expect "state events rejects a line without a type" 2 "no type"
( cd "$RUN" && printf '%s\n' 'Which "status" field?' | "$CLI" state await question )
check "a question can come from stdin" '[[ "$(jq -r .pending.text "$RUN/.sf-adsd/state.json")" == "Which \"status\" field?" ]]'

# Archive: a new request in a folder that holds another run.
new_run_folder
( cd "$RUN" && "$CLI" state init --model m >/dev/null && "$CLI" state stage-start build >/dev/null )
echo "old request" > "$RUN/.sf-adsd/request.md"; echo "url" > "$RUN/.sf-adsd/design.md"; echo "/x/sf-adsd" > "$RUN/.sf-adsd/cli-path"
OLD="$(jq -r .run_id "$RUN/.sf-adsd/state.json")"
run /dev/null bash -c 'cd "$1" && "$2" state archive' _ "$RUN" "$CLI"
expect "archive moves the run" 0 "Archived run $OLD"
A="$RUN/.sf-adsd/archive/$OLD"
check "archive keeps the old state, log and notes" '[[ -f "$A/state.json" && -f "$A/log/run.jsonl" && -f "$A/request.md" && -f "$A/design.md" ]]'
check "archive logs the archiving in the old log" '[[ "$(tail -1 "$A/log/run.jsonl" | jq -r .type)" == run_archived ]]'
check "archive leaves no state behind" '[[ ! -e "$RUN/.sf-adsd/state.json" && ! -e "$RUN/.sf-adsd/request.md" ]]'
check "archive keeps the CLI path" '[[ -f "$RUN/.sf-adsd/cli-path" ]]'
sleep 1
run /dev/null bash -c 'cd "$1" && "$2" state init --model m2' _ "$RUN" "$CLI"
expect "init after archive starts a new run" 0 "Run initialised"
check "the new run has a new id" '[[ "$(jq -r .run_id "$RUN/.sf-adsd/state.json")" != "$OLD" ]]'
run /dev/null bash -c 'cd "$1" && rm -f .sf-adsd/state.json && "$2" state archive' _ "$RUN" "$CLI"
expect "archive without a run says so" 3 "not initialised"

# Release test level, decided at a gate.
new_run_folder
( cd "$RUN" && "$CLI" state init --model m >/dev/null && "$CLI" state stage-start gate2 >/dev/null )
run /dev/null bash -c 'cd "$1" && "$2" state test-level RunSpecifiedTests </dev/null' _ "$RUN" "$CLI"
expect "RunSpecifiedTests without classes means the run's own" 0 "RunSpecifiedTests (the run's own test classes)"
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status names the run's own test classes" 0 "Release test level: RunSpecifiedTests (the run's own test classes)"
run /dev/null bash -c 'cd "$1" && "$2" state test-level RunAllTests </dev/null' _ "$RUN" "$CLI"
expect "an unknown test level exits 2" 2 "Usage"
run /dev/null bash -c 'cd "$1" && echo "older classes do not compile" | "$2" state test-level RunSpecifiedTests "LoanTest, LoanAccessTest"' _ "$RUN" "$CLI"
expect "test-level records the level" 0 "RunSpecifiedTests"
check "test-level stores level, classes, reason and gate" '[[ "$(jq -c ".release_tests | {level, tests, reason, decided_in}" "$RUN/.sf-adsd/state.json")" == "{\"level\":\"RunSpecifiedTests\",\"tests\":[\"LoanTest\",\"LoanAccessTest\"],\"reason\":\"older classes do not compile\",\"decided_in\":\"gate2\"}" ]]'
check "test-level logs the decision" '[[ "$(tail -1 "$RUN/.sf-adsd/log/run.jsonl" | jq -r .type)" == release_test_level ]]'
