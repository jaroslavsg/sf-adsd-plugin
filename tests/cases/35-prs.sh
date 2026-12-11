# Story PR state (sf-adsd prs) and hand edits made on a PR (sf-adsd pr-edits).
new_run_folder
LOG="$RUN/.sf-adsd/log/run.jsonl"
U1=https://github.com/acme/proj/pull/1 U2=https://github.com/acme/proj/pull/2 U3=https://github.com/acme/proj/pull/3
U4=https://github.com/acme/proj/pull/4 U5=https://github.com/acme/proj/pull/5 U6=https://github.com/acme/proj/pull/6
bash -c 'cd "$1" && "$2" state init --model m' _ "$RUN" "$CLI" >/dev/null

# Commits: C1 comes from another branch and is already in the feature branch's history; A is what the
# plugin pushed (head_sha); B is a hand-made commit touching x.xml; M is a merge commit that also
# changes y.xml (merge commits are not hand edits).
G() { git -C "$RUN" "$@"; }
G switch -q -c other; mkdir -p "$RUN/force-app"; echo c1 > "$RUN/force-app/c.xml"; G add -A; G commit -qm C1
C1="$(G rev-parse HEAD)"
G switch -q -c feature/PRAC-2; echo a > "$RUN/force-app/a.xml"; G add -A; G commit -qm A
SHA_A="$(G rev-parse HEAD)"
echo x > "$RUN/force-app/x.xml"; G add -A; G commit -qm B
SHA_B="$(G rev-parse HEAD)"
echo y > "$RUN/force-app/y.xml"; G add -A
SHA_M="$(G commit-tree "$(G write-tree)" -p "$SHA_B" -p "$C1" -m M)"
G reset -q --hard "$SHA_M"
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
