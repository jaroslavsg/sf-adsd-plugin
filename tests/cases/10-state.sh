# Run state: state.json and the run log.
new_run_folder
STATE="$RUN/.sf-adsd/state.json" LOG="$RUN/.sf-adsd/log/run.jsonl"

run /dev/null env HOME="$FIXTURES/home" bash -c 'cd "$1" && "$2" state init --model test-model' _ "$RUN" "$CLI"
expect "init succeeds" 0 "initialised"
check "init records the model" '[[ "$(jq -r .model "$STATE")" == test-model ]]'
check "init records the plugin version" '[[ "$(jq -r .plugin_version "$STATE")" == 0.1.0 ]]'
check "init starts at the setup stage" '[[ "$(jq -r .stage "$STATE")" == setup ]]'
check "init lists the enabled user plugins" '[[ "$(jq -c .user_config.plugins "$STATE")" == "[\"x@y\"]" ]]'
check "init records that no user CLAUDE.md exists" '[[ "$(jq -r .user_config.claude_md "$STATE")" == false ]]'
check "init keeps run state out of git" 'grep -qx ".sf-adsd/" "$RUN/.git/info/exclude"'
started="$(jq -r .started_at "$STATE")"

sleep 1
run /dev/null bash -c 'cd "$1" && "$2" state init --model other' _ "$RUN" "$CLI"
expect "init twice is a no-op" 0 "already initialised"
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
