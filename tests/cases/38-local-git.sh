# git.mode local: story branches stay local (no push, no GitHub); the person merges them into the integration branch.
new_run_folder
jq '.git.mode = "local"' "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"
LOG="$RUN/.sf-adsd/log/run.jsonl"
G() { git -C "$RUN" "$@"; }
cli() { run /dev/null bash -c 'cd "$1" && shift && "$@"' _ "$RUN" "$CLI" "$@"; }
bash -c 'cd "$1" && "$2" state init --model m && "$2" state stage-start build' _ "$RUN" "$CLI" >/dev/null
export FAKE_GH_SCENARIO=/dev/null
G switch -q -c feature/PRAC-1; mkdir -p "$RUN/force-app"; echo a > "$RUN/force-app/a.xml"; G add -A; G commit -qm "PRAC-1: object"
run /dev/null bash -c 'cd "$1" && printf "body\n" | "$2" story-done PRAC-1 feature/PRAC-1 run/test "PRAC-1: object"' _ "$RUN" "$CLI"
expect "local story-done pushes nothing" 0 "nothing pushed"
check "local story-done prints local:<branch> last" '[[ "$(tail -1 <<<"$OUT")" == "local:feature/PRAC-1" ]]'
check "local story-done calls neither gh nor a push" '[[ ! -s "$FAKE_GH_LOG" ]] && [[ -z "$(G remote)" ]]'
check "local story-done logs the pr event with url local:<branch>" 'jq -se "any(.[]; .type == \"pr\" and .url == \"local:feature/PRAC-1\" and .branch == \"feature/PRAC-1\")" "$LOG" >/dev/null'
G switch -q run/test
G switch -q -c feature/PRAC-2; echo b > "$RUN/force-app/b.xml"; G add -A; G commit -qm "PRAC-2: flow"
bash -c 'cd "$1" && printf "b\n" | "$2" story-done PRAC-2 feature/PRAC-2 run/test "PRAC-2: flow"' _ "$RUN" "$CLI" >/dev/null
G switch -q run/test
cli prs build
expect "prs reads unmerged local branches as OPEN" 1 "OPEN PRAC-1 local:feature/PRAC-1"
check "prs asks gh nothing in local mode" '[[ ! -s "$FAKE_GH_LOG" ]]'
G merge -q --no-ff -m "Merge PRAC-1" feature/PRAC-1
cli prs build
expect "prs reads a merged local branch as MERGED" 1 "MERGED PRAC-1 local:feature/PRAC-1"
G branch -q -D feature/PRAC-2
cli prs build
expect "an unmerged local branch that was deleted is CLOSED" 0 "CLOSED PRAC-2 local:feature/PRAC-2"
G branch -q -d feature/PRAC-1
cli prs build
expect "a merged local branch that was deleted is MERGED" 0 "MERGED PRAC-1 local:feature/PRAC-1"
# A commit the person adds on the branch before merging is a hand edit.
G switch -q -c feature/PRAC-3; echo c > "$RUN/force-app/c.xml"; G add -A; G commit -qm "PRAC-3: page"
bash -c 'cd "$1" && printf "c\n" | "$2" story-done PRAC-3 feature/PRAC-3 run/test "PRAC-3: page"' _ "$RUN" "$CLI" >/dev/null
echo hand > "$RUN/force-app/hand.xml"; G add -A; G commit -qm "tweak by hand"
G switch -q run/test; G merge -q --no-ff -m "Merge PRAC-3" feature/PRAC-3
bash -c 'cd "$1" && "$2" state stage-start gate3' _ "$RUN" "$CLI" >/dev/null
cli pr-edits build
expect "pr-edits counts commits added on a local branch" 0 "local:feature/PRAC-3: 1 commits by hand, 1 files"
check "the hand edit names the file" 'jq -se "any(.[]; .type == \"hand_edit\" and .file == \"force-app/hand.xml\" and .pr == \"local:feature/PRAC-3\")" "$LOG" >/dev/null'
