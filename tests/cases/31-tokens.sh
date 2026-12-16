# sf-adsd tokens: the breakdown by stage, agent, agent start-up and tool results, with weighted tokens.
new_run_folder
( cd "$RUN" && "$CLI" state init --model m >/dev/null )
# Run start 10:00:00, refine 10:00 to 10:20, design from 10:40 (running); 10:30 is between stages.
jq '.started_at = "2026-01-10T10:00:00Z"
    | .stages = {refine: {started_at: "2026-01-10T10:00:00Z", ended_at: "2026-01-10T10:20:00Z"},
                 design: {started_at: "2026-01-10T10:40:00Z", ended_at: null}}' "$RUN/.sf-adsd/state.json" > "$TMP/st.json" \
  && mv "$TMP/st.json" "$RUN/.sf-adsd/state.json"
TR="$TMP/transcripts"; rm -rf "$TR"; mkdir -p "$TR/t2/subagents"
chars() { printf "%${1}s" "" | tr " " x; }
A() { # A <ts> <id> <model> <usage-json> [<content-json>]: an assistant line
  jq -nc --arg ts "$1" --arg id "$2" --arg m "$3" --argjson u "$4" --argjson c "${5:-[]}" \
    '{type: "assistant", timestamp: $ts, message: {id: $id, model: $m, usage: $u, content: $c}}'; }
R() { # R <ts> <tool_use_id> <content-json>: a user line with a tool result
  jq -nc --arg ts "$1" --arg id "$2" --argjson c "$3" '{type: "user", timestamp: $ts, message: {role: "user", content: [{type: "tool_result", tool_use_id: $id, content: $c}]}}'; }
{ echo '{"type":"user","timestamp":"2026-01-10T09:29:00Z","message":{"role":"user","content":"hi"}}'
  A 2026-01-10T09:30:00.500Z old m-main '{"input_tokens":1,"output_tokens":1000}'
  A 2026-01-10T10:00:00.250Z m1 m-main '{"input_tokens":10,"output_tokens":100,"cache_creation_input_tokens":2000,"cache_read_input_tokens":0,"cache_creation":{"ephemeral_5m_input_tokens":0,"ephemeral_1h_input_tokens":2000}}' \
    '[{"type":"tool_use","id":"tu1","name":"Bash","input":{"command":"ls","description":"List files"}}]'
  A 2026-01-10T10:00:00.300Z m1 m-main '{"input_tokens":10,"output_tokens":100,"cache_creation_input_tokens":2000,"cache_read_input_tokens":0,"cache_creation":{"ephemeral_5m_input_tokens":0,"ephemeral_1h_input_tokens":2000}}'
  R 2026-01-10T10:00:05Z tu1 "\"$(chars 400)\""
  echo 'not json'
  A 2026-01-10T10:30:00Z m2 m-main '{"input_tokens":5,"output_tokens":20,"cache_creation_input_tokens":400,"cache_read_input_tokens":10000}' \
    '[{"type":"tool_use","id":"tu2","name":"Read","input":{"file_path":"/x/design.md"}}]'
  R 2026-01-10T10:30:01Z tu2 "[{\"type\":\"text\",\"text\":\"$(chars 800)\"}]"
} > "$TR/t2.jsonl"
{ A 2026-01-10T10:45:00Z s1 m-sub '{"input_tokens":1,"output_tokens":50,"cache_creation_input_tokens":3000,"cache_read_input_tokens":0,"cache_creation":{"ephemeral_5m_input_tokens":3000,"ephemeral_1h_input_tokens":0}}' \
    '[{"type":"tool_use","id":"tu3","name":"mcp__plugin_sf-adsd_atlassian__getConfluenceContent","input":{}}]'
  R 2026-01-10T10:45:02Z tu3 "\"$(chars 4000)\""
  A 2026-01-10T10:50:00Z s2 m-sub '{"input_tokens":1,"output_tokens":10,"cache_read_input_tokens":5000}'
} > "$TR/t2/subagents/agent-b.jsonl"
echo '{"agentType":"sf-adsd:sf-apex-dev","description":"Build PRAC-1"}' > "$TR/t2/subagents/agent-b.meta.json"
A 2026-01-10T10:46:00Z c1 m-sub '{"input_tokens":0,"output_tokens":1}' > "$TR/t2/subagents/agent-c.jsonl"
echo '{"agentType":"x"}' > "$TR/t2/subagents/agent-c.prefix.json"
jq -nc --arg cwd "$RUN" --arg t "$TR/t2.jsonl" '{session_id: "t2", transcript_path: $t, cwd: $cwd, prompt: "go"}' | "$CLI" hook prompt

run /dev/null bash -c 'cd "$1" && "$2" tokens' _ "$RUN" "$CLI"
TOK="$RUN/.sf-adsd/log/tokens.json"
J() { jq -c "$1" "$TOK"; }
expect "tokens still prints the total line" 0 "Total: input 17, output 181, cache write 5400, cache read 15000 (3 transcripts)"
expect "tokens says the weights are approximate" 0 "approximate weights, only to rank"
expect "tokens prints the stages" 0 "By stage:"
expect "tokens prints the agents by name and description" 0 "sf-adsd:sf-apex-dev (Build PRAC-1)"
expect "tokens prints the largest tool results" 0 "Largest tool results:"
check "tokens leaves out messages before the run start" '[[ "$(J .total.output_tokens)" == 181 ]]'
check "tokens counts a message in the run start second" '[[ "$(J ".by_stage[] | select(.name == \"refine\") | .calls")" == 1 ]]'
check "tokens keeps the old fields" '[[ "$(J "[(.models | keys), .transcripts, .missing]")" == "[[\"m-main\",\"m-sub\"],3,[]]" ]]'
check "tokens writes the weights" '[[ "$(J .weights.cache_write_1h)" == 2 ]]'
check "weighted tokens use the 5m/1h split, else cache_creation x1.25" '[[ "$(J .weighted)" == 10672 ]]'
check "by_stage is sorted by weighted, with between stages" '[[ "$(J "[.by_stage[] | [.name, .calls, .weighted]]")" == "[[\"design\",3,4557],[\"refine\",1,4510],[\"between stages\",1,1605]]" ]]'
check "by_stage rows have output, cache write and cache read" '[[ "$(J ".by_stage[0] | [.output, .cache_write, .cache_read]")" == "[61,3000,5000]" ]]'
check "by_agent names the main session and subagents" '[[ "$(J "[.by_agent[] | [.name, .calls, .weighted]]")" == "[[\"main session\",2,6115],[\"sf-adsd:sf-apex-dev (Build PRAC-1)\",2,4552],[\"agent (agent-c)\",1,5]]" ]]'
check "agent start-up is the cache write of each agent's first call" '[[ "$(J "[.agent_startup[] | [.name, .first_call_cache_write]]")" == "[[\"sf-adsd:sf-apex-dev (Build PRAC-1)\",3000],[\"main session\",2000],[\"agent (agent-c)\",0]]" ]]'
check "tool results are totalled per tool name" '[[ "$(J "[.tool_results_by_tool[] | [.tool, .count, .approx_tokens]]")" == "[[\"mcp__plugin_sf-adsd_atlassian__getConfluenceContent\",1,1000],[\"Read: design.md\",1,200],[\"Bash\",1,100]]" ]]'
check "the largest tool result names its agent" '[[ "$(J ".largest_tool_results[0] | [.tool, .agent, .approx_tokens]")" == "[\"mcp__plugin_sf-adsd_atlassian__getConfluenceContent\",\"sf-adsd:sf-apex-dev (Build PRAC-1)\",1000]" ]]'
check "a Bash result keeps its description" '[[ "$(J ".largest_tool_results | map(.tool) | index(\"Bash: List files\") != null")" == true ]]'
run /dev/null bash -c 'cd "$1" && "$2" status' _ "$RUN" "$CLI"
expect "status reads the new tokens.json" 0 "Claude tokens: input 17, output 181"

# A finished run stops counting when its done stage starts: later work in the session is not the run's.
jq '.stages.done = {started_at: "2026-01-10T10:47:00Z", ended_at: null}' "$RUN/.sf-adsd/state.json" > "$TMP/st.json" && mv "$TMP/st.json" "$RUN/.sf-adsd/state.json"
run /dev/null bash -c 'cd "$1" && "$2" tokens' _ "$RUN" "$CLI"
expect "tokens says where a finished run ends" 0 "to the end of the run 2026-01-10T10:47:00Z"
check "tokens leaves out messages after the done stage starts" '[[ "$(J .total.output_tokens)" == 171 && "$(J .counted_to)" == "\"2026-01-10T10:47:00Z\"" ]]'

# No transcripts at all: an empty report, not a hang on stdin.
new_run_folder
( cd "$RUN" && "$CLI" state init --model m >/dev/null )
run /dev/null bash -c 'cd "$1" && "$2" tokens < /dev/null' _ "$RUN" "$CLI"
expect "tokens with no transcripts" 0 "Total: input 0, output 0, cache write 0, cache read 0 (0 transcripts)"
