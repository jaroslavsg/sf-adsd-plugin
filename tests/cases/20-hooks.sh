# Hooks: prompt log, edit log, session start.
new_run_folder
PROMPTS="$RUN/.sf-adsd/log/prompts.jsonl" EDITS="$RUN/.sf-adsd/log/edits.jsonl" STATE="$RUN/.sf-adsd/state.json"
( cd "$RUN" && "$CLI" state init --model test-model >/dev/null && "$CLI" state stage-start refine >/dev/null )

# hook_input <cwd> <jq-object-body>: prints a hook input JSON with common fields.
hook_input() { jq -nc --arg cwd "$1" "{session_id: \"s1\", transcript_path: \"/tmp/t/s1.jsonl\", cwd: \$cwd} + ($2)"; }

tricky=$'He said "stop".\n\nThen 🙂 and {"a":1} \\ done'
run /dev/null bash -c 'hook_input() { jq -nc --arg cwd "$1" --arg p "$2" "{session_id: \"s1\", prompt_id: \"p1\", transcript_path: \"/tmp/t/s1.jsonl\", cwd: \$cwd, prompt: \$p}"; }; hook_input "$1" "$2" | "$3" hook prompt' _ "$RUN" "$tricky" "$CLI"
expect "prompt hook exits 0" 0 ""
check "prompt log is one valid JSON line" '[[ "$(wc -l < "$PROMPTS" | tr -d " ")" == 1 ]] && jq -e . "$PROMPTS" >/dev/null'
check "prompt text is kept exactly" '[[ "$(jq -r .prompt "$PROMPTS")" == "$tricky" ]]'
check "unprompted message is steering in the current stage" '[[ "$(jq -r "[.kind,.stage,.session_id,.transcript_path] | join(\" \")" "$PROMPTS")" == "steering refine s1 /tmp/t/s1.jsonl" ]]'

( cd "$RUN" && "$CLI" state await gate )
hook_input "$RUN" '{prompt: "ok"}' | "$CLI" hook prompt
check "reply after await gate is a gate message" '[[ "$(tail -1 "$PROMPTS" | jq -r .kind)" == gate ]]'
check "pending is cleared after the reply" '[[ "$(jq -r .pending "$STATE")" == null ]]'
( cd "$RUN" && "$CLI" state await question "Which object?" )
hook_input "$RUN" '{prompt: "Order__c"}' | "$CLI" hook prompt
check "reply after await question is an answer" '[[ "$(tail -1 "$PROMPTS" | jq -r .kind)" == answer ]]'
( cd "$RUN" && "$CLI" state await gate )
hook_input "$RUN" '{prompt: "/sf-adsd:status"}' | "$CLI" hook prompt
check "a slash command is a command" '[[ "$(tail -1 "$PROMPTS" | jq -r .kind)" == command ]]'
check "a slash command keeps the gate pending" '[[ "$(jq -r .pending.kind "$STATE")" == gate ]]'

hook_input "$RUN" '{tool_name: "Write", tool_input: {file_path: ($cwd + "/force-app/main/default/classes/X.cls")}}' | "$CLI" hook edit
check "edit hook logs the file relative to the run folder" '[[ "$(tail -1 "$EDITS" | jq -r "[.tool,.file,.stage] | join(\" \")")" == "Write force-app/main/default/classes/X.cls refine" ]]'

run /dev/null bash -c 'jq -nc --arg cwd "$1" "{session_id: \"s2\", source: \"clear\", cwd: \$cwd}" | "$2" hook session-start' _ "$RUN" "$CLI"
expect "session start announces the CLI path" 0 "$CLI"
expect "session start names the current stage" 0 "refine"
expect "session start says how to resume" 0 "/sf-adsd:deliver"
( cd "$RUN" && "$CLI" state stage-start done >/dev/null )
run /dev/null bash -c 'jq -nc --arg cwd "$1" "{session_id: \"s2\", source: \"clear\", cwd: \$cwd}" | "$2" hook session-start' _ "$RUN" "$CLI"
expect "session start after a finished run says how to start a new one" 0 "is finished" "Resume with"
check "session start writes the CLI path file" '[[ "$(cat "$RUN/.sf-adsd/cli-path")" == "$CLI" ]]'

OUTSIDE="$TMP/not a run folder"; mkdir -p "$OUTSIDE"
for h in prompt edit session-start stop; do
  run /dev/null bash -c 'jq -nc --arg cwd "$1" "{session_id: \"s3\", cwd: \$cwd, prompt: \"hi\", tool_name: \"Write\", tool_input: {file_path: (\$cwd + \"/a\")}}" | "$2" hook "$3"' _ "$OUTSIDE" "$CLI" "$h"
  check "$h hook outside a run folder is silent" '[[ $RC == 0 && -z "$OUT" ]]'
done
check "no state folder is created outside a run folder" '[[ ! -e "$OUTSIDE/.sf-adsd" ]]'

new_run_folder
run /dev/null bash -c 'jq -nc --arg cwd "$1" "{session_id: \"s4\", source: \"startup\", cwd: \$cwd}" | "$2" hook session-start' _ "$RUN" "$CLI"
expect "session start before any run says how to start" 0 "No run yet"
check "session start keeps run state out of git" 'grep -qx ".sf-adsd/" "$RUN/.git/info/exclude"'
run /dev/null bash -c 'echo "not json" | "$1" hook prompt' _ "$CLI"
check "a broken hook input never blocks" '[[ $RC == 0 ]]'

LINK="$TMP/link to run"; ln -s "$RUN" "$LINK"
( cd "$RUN" && "$CLI" state init --model m >/dev/null )
hook_input "$LINK" '{tool_name: "Edit", tool_input: {file_path: ($cwd + "/README.md")}}' | "$CLI" hook edit
check "edit through a symlinked path is still relative" '[[ "$(tail -1 "$RUN/.sf-adsd/log/edits.jsonl" | jq -r .file)" == README.md ]]'

# Session start puts the CLI on PATH for Claude's Bash commands, once.
ENVF="$TMP/claude env"; : > "$ENVF"
for i in 1 2; do jq -nc --arg cwd "$RUN" '{session_id: "s2", source: "startup", cwd: $cwd}' | CLAUDE_ENV_FILE="$ENVF" "$CLI" hook session-start >/dev/null; done
check "session start adds the CLI folder to PATH once" '[[ "$(grep -c "export PATH=" "$ENVF")" == 1 ]]'
check "the PATH line works in a shell" '( source "$ENVF"; [[ "$(command -v sf-adsd)" == "$PLUGIN/scripts/sf-adsd" ]] )'

# An older installed sf-adsd's PATH line is replaced, so this version is first on PATH.
OLD1="$TMP/plugins/cache/sf-adsd/sf-adsd/0.2.0/scripts" OLD2="$TMP/plugins/cache/my market/sf-adsd/0.3.0/scripts"
for d in "$OLD1" "$OLD2"; do mkdir -p "$d"; printf '#!/bin/sh\necho old\n' > "$d/sf-adsd"; chmod +x "$d/sf-adsd"; done
MINE="$(printf 'export PATH=%q:"$PATH"' "$PLUGIN/scripts")"
{ echo 'export FOO=1'
  printf 'export PATH=%q:"$PATH"\n' "$OLD1"
  echo "$MINE"
  printf 'export PATH=%q:"$PATH"\n' "$OLD2"
  echo 'export PATH=/opt/other/scripts:"$PATH"'; } > "$ENVF"
jq -nc --arg cwd "$RUN" '{session_id: "s2", source: "startup", cwd: $cwd}' | CLAUDE_ENV_FILE="$ENVF" "$CLI" hook session-start >/dev/null
check "session start removes other sf-adsd versions from PATH" '! grep -q "/0\.[23]\.0/scripts" "$ENVF"'
check "session start keeps the other lines" 'grep -qx "export FOO=1" "$ENVF" && grep -qxF "export PATH=/opt/other/scripts:\"\$PATH\"" "$ENVF"'
check "this version's PATH line is last and once" '[[ "$(tail -1 "$ENVF")" == "$MINE" && "$(grep -cxF -- "$MINE" "$ENVF")" == 1 ]]'
check "plain sf-adsd is this version after the env file" '( export PATH="$OLD1:$PATH"; source "$ENVF"; [[ "$(command -v sf-adsd)" == "$PLUGIN/scripts/sf-adsd" ]] )'
