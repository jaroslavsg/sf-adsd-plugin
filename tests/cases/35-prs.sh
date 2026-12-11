# Story PR state (sf-adsd prs) and hand edits made on a PR (sf-adsd pr-edits).
new_run_folder
LOG="$RUN/.sf-adsd/log/run.jsonl"
U1=https://github.com/acme/proj/pull/1 U2=https://github.com/acme/proj/pull/2 U3=https://github.com/acme/proj/pull/3
U4=https://github.com/acme/proj/pull/4 U5=https://github.com/acme/proj/pull/5 U6=https://github.com/acme/proj/pull/6
bash -c 'cd "$1" && "$2" state init --model m' _ "$RUN" "$CLI" >/dev/null

# Commits: A is what the plugin pushed (head_sha); B is a hand-made commit touching x.xml. Then another
# story lands force-app/y.xml on run/test and the PR branch is updated with a real merge (M): only B counts.
G() { git -C "$RUN" "$@"; }
G switch -q -c feature/PRAC-2; mkdir -p "$RUN/force-app"; echo a > "$RUN/force-app/a.xml"; G add -A; G commit -qm A
SHA_A="$(G rev-parse HEAD)"
echo x > "$RUN/force-app/x.xml"; G add -A; G commit -qm B
SHA_B="$(G rev-parse HEAD)"
G switch -q run/test; echo y > "$RUN/force-app/y.xml"; G add -A; G commit -qm "other story"
G switch -q feature/PRAC-2; G merge -q --no-ff -m M run/test
SHA_M="$(G rev-parse HEAD)"
SHA_NONE=0123456789012345678901234567890123456789

ev() { bash -c 'cd "$1" && "$2" state event pr "$3"' _ "$RUN" "$CLI" "$(jq -nc --arg s "$1" --arg u "$2" --arg b "$3" --arg h "$4" '{story:$s,url:$u,branch:$b,base:"run/test",head_sha:$h}')"; }
st() { bash -c 'cd "$1" && "$2" state stage-start "$3"' _ "$RUN" "$CLI" "$1" >/dev/null; }
cli() { run /dev/null bash -c 'cd "$1" && shift && "$@"' _ "$RUN" "$@"; }
# scenario <u2-state> <u2-head> <u3-state> <u3-mergeable> [<u4-state> <u4-head>]: what gh says about the PRs
scenario() {
  cat > "$TMP/gh-prs.sh" <<SH
respond() {
  case "\$*" in
    "pr view $U2 --json state,mergeable,headRefOid") echo '{"state":"$1","mergeable":"UNKNOWN","headRefOid":"$2"}' ;;
    "pr view $U3 --json state,mergeable,headRefOid") echo '{"state":"$3","mergeable":"$4","headRefOid":"$SHA_A"}' ;;
    "pr view $U4 --json state,mergeable,headRefOid") echo '{"state":"${5:-MERGED}","mergeable":"UNKNOWN","headRefOid":"${6:-$SHA_A}"}' ;;
    "pr view $U5 --json state,mergeable,headRefOid") echo '{"state":"OPEN","mergeable":"MERGEABLE","headRefOid":"$SHA_A"}' ;;
    "pr view $U6 --json state,mergeable,headRefOid") echo '{"state":"MERGED","mergeable":"UNKNOWN","headRefOid":"$SHA_NONE"}' ;;
    *) echo "no such pull request" >&2; return 1 ;;
  esac
}
SH
  export FAKE_GH_SCENARIO="$TMP/gh-prs.sh"
}

st build
ev PRAC-2 "$U1" feature/PRAC-2 "$SHA_A"
ev PRAC-2 "$U2" feature/PRAC-2 "$SHA_A"
ev PRAC-3 "$U3" feature/PRAC-3 "$SHA_A"

scenario MERGED "$SHA_M" OPEN CONFLICTING
cli "$CLI" prs build
expect "prs exits 1 while a PR is open" 1 "MERGED PRAC-2 $U2"
expect "prs marks a conflict" 1 "OPEN PRAC-3 $U3 (conflict)"
expect "prs uses only the latest PR per branch" 1 "OPEN PRAC-3" "$U1"

scenario MERGED "$SHA_M" MERGED UNKNOWN
cli "$CLI" prs build
expect "prs exits 0 when all are merged" 0 "MERGED PRAC-3 $U3"
scenario MERGED "$SHA_M" CLOSED UNKNOWN
cli "$CLI" prs build
expect "a closed PR is not open" 0 "CLOSED PRAC-3 $U3"

cli "$CLI" prs deploy
expect "prs rejects an unknown stage" 2 "Usage"
cli "$CLI" prs
expect "prs needs a stage" 2 "Usage"
cli "$CLI" pr-edits deploy
expect "pr-edits rejects an unknown stage" 2 "Usage"

# Hand edits: only the non-merge commit B counts.
scenario MERGED "$SHA_M" OPEN MERGEABLE
cli "$CLI" pr-edits build
expect "pr-edits reports commits and files" 0 "$U2: 1 commits by hand, 1 files"
check "pr-edits logs one hand_edit" '[[ "$(jq -s "[.[] | select(.type==\"hand_edit\")] | length" "$LOG")" == 1 ]]'
check "the hand_edit names the file, stage and PR" '[[ "$(jq -sr ".[] | select(.type==\"hand_edit\") | [.file,.in_stage,.pr] | join(\" \")" "$LOG")" == "force-app/x.xml gate3 $U2" ]]'
check "pr-edits logs pr_checked" '[[ "$(jq -sr ".[] | select(.type==\"pr_checked\") | [.url,(.commits|tostring)] | join(\" \")" "$LOG")" == "$U2 1" ]]'
cli "$CLI" pr-edits build
expect "pr-edits twice succeeds" 0 ""
check "pr-edits twice logs nothing new" '[[ "$(jq -s "[.[] | select(.type==\"hand_edit\" or .type==\"pr_checked\")] | length" "$LOG")" == 2 ]]'

# A hand edit logged earlier without a PR (from the snapshot logic) does not hide one found on a PR.
echo '{"ts":"x","stage":"build","type":"hand_edit","file":"force-app/q.xml","in_stage":"build"}' >> "$LOG"
ev PRAC-7 "$U4" feature/PRAC-7 "$SHA_A"
scenario MERGED "$SHA_M" OPEN MERGEABLE MERGED "$SHA_B"
cli "$CLI" pr-edits build
expect "pr-edits reads the next merged PR" 0 "$U4: 1 commits by hand, 1 files"
check "the same file on another PR is logged again" '[[ "$(jq -s "[.[] | select(.type==\"hand_edit\" and .file==\"force-app/x.xml\")] | length" "$LOG")" == 2 ]]'

# Commits missing from the local repo.
ev PRAC-8 "$U6" feature/PRAC-8 "$SHA_A"
cli "$CLI" pr-edits build
expect "pr-edits says when commits are not local" 1 "$U6: commits not in the local repo; run git pull --ff-only first"
check "no pr_checked for the unreadable PR" '! jq -e --arg u "$U6" "select(.type==\"pr_checked\" and .url==\$u)" "$LOG" >/dev/null'

# A gh failure.
scenario MERGED "$SHA_M" OPEN MERGEABLE
ev PRAC-9 https://github.com/acme/proj/pull/99 feature/PRAC-9 "$SHA_A"
cli "$CLI" prs build
expect "prs exits 3 when gh fails for a PR" 3 "UNKNOWN PRAC-9 https://github.com/acme/proj/pull/99: no such pull request"

# A PR logged at the gate (stage gate3) belongs to the build; qa reads qa and gate4.
st gate3
ev PRAC-4 "$U5" feature/PRAC-4 "$SHA_A"
cli "$CLI" prs build
expect "prs build includes a PR logged in gate3" 3 "OPEN PRAC-4 $U5"
st qa
ev PRAC-5 "$U4" fix/PRAC-5 "$SHA_A"
cli "$CLI" prs qa
expect "prs qa lists a PR logged in qa" 0 "MERGED PRAC-5 $U4" "PRAC-4"
export FAKE_GH_SCENARIO=/dev/null

# An unreadable run log is not "no PRs".
new_run_folder
LOG="$RUN/.sf-adsd/log/run.jsonl"
bash -c 'cd "$1" && "$2" state init --model m' _ "$RUN" "$CLI" >/dev/null
st build
echo '{"ts":"x","stage":"build","type":"pr","story":"PRAC-1","url":"'"$U5"'"}' >> "$LOG"
scenario MERGED "$SHA_M" OPEN MERGEABLE
cli "$CLI" prs build
expect "a PR event without a branch is still listed" 1 "OPEN PRAC-1 $U5"
echo 'not json' >> "$LOG"
cli "$CLI" prs build
expect "prs exits 3 on a corrupt run log" 3 "cannot read the run log"
cli "$CLI" pr-edits build
expect "pr-edits exits 3 on a corrupt run log" 3 "cannot read the run log"
export FAKE_GH_SCENARIO=/dev/null

# Dropped stories are left out of prs and pr-edits; a story rebuilt on feature/<KEY>-2 replaces its old branch.
new_run_folder
LOG="$RUN/.sf-adsd/log/run.jsonl"
bash -c 'cd "$1" && "$2" state init --model m' _ "$RUN" "$CLI" >/dev/null
st build
ev PRAC-2 "$U2" feature/PRAC-2 "$SHA_A"
ev PRAC-3 "$U5" feature/PRAC-3 "$SHA_A"
ev PRAC-8 "$U6" feature/PRAC-8 "$SHA_A"
scenario MERGED "$SHA_A" CLOSED UNKNOWN
cli "$CLI" prs build
expect "an open PR of a story not dropped makes prs exit 1" 1 "OPEN PRAC-3 $U5"
drop() { bash -c 'cd "$1" && "$2" state event story_dropped "$3"' _ "$RUN" "$CLI" "{\"story\":\"$1\",\"gate\":3}"; }
drop PRAC-3; drop PRAC-8
cli "$CLI" prs build
expect "a dropped story's open PR is not listed and does not make prs exit 1" 0 "MERGED PRAC-2 $U2" "PRAC-3"
scenario OPEN "$SHA_A" CLOSED UNKNOWN
cli "$CLI" pr-edits build
expect "pr-edits leaves out a dropped story" 0 "" "$U6"
scenario MERGED "$SHA_A" CLOSED UNKNOWN
ev PRAC-4 "$U3" feature/PRAC-4 "$SHA_A"
cli "$CLI" prs build
expect "a closed story PR is listed" 0 "CLOSED PRAC-4 $U3"
ev PRAC-4 "$U4" feature/PRAC-4-2 "$SHA_A"
cli "$CLI" prs build
expect "a story rebuilt on feature/<KEY>-2 replaces its closed PR" 0 "MERGED PRAC-4 $U4" "$U3"
ev PRAC-4 "$U2" fix/PRAC-4 "$SHA_A"
cli "$CLI" prs build
expect "a fix branch of the same story is still listed" 0 "MERGED PRAC-4 $U2"
export FAKE_GH_SCENARIO=/dev/null

# Fix PRs: the latest per fix key replaces an earlier closed one; different keys are both listed.
new_run_folder
LOG="$RUN/.sf-adsd/log/run.jsonl"
bash -c 'cd "$1" && "$2" state init --model m' _ "$RUN" "$CLI" >/dev/null
st qa
ev BUG-1 "$U3" fix/BUG-1 "$SHA_A"
scenario MERGED "$SHA_A" CLOSED UNKNOWN
cli "$CLI" prs qa
expect "a closed fix PR is listed" 0 "CLOSED BUG-1 $U3"
ev BUG-1 "$U4" fix/BUG-1-2 "$SHA_A"
cli "$CLI" prs qa
expect "a fix redone on fix/<key>-2 replaces the closed one" 0 "MERGED BUG-1 $U4" "$U3"
ev BUG-2 "$U2" fix/BUG-2 "$SHA_A"
cli "$CLI" prs qa
expect "fix PRs for two keys are both listed (first)" 0 "MERGED BUG-1 $U4"
expect "fix PRs for two keys are both listed (second)" 0 "MERGED BUG-2 $U2"
ev EPIC-1 "$U5" docs/EPIC-1 "$SHA_A"
cli "$CLI" prs qa
expect "a docs PR is listed beside the fix PRs" 1 "OPEN EPIC-1 $U5"
export FAKE_GH_SCENARIO=/dev/null
