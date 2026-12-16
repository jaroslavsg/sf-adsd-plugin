# sf-adsd story-done: checks a story branch, pushes it and opens or reuses its pull request.
new_run_folder
LOG="$RUN/.sf-adsd/log/run.jsonl"
G() { git -C "$RUN" "$@"; }
ORIGIN="$TMP/origin repo.git"; rm -rf "$ORIGIN"; git init -q --bare "$ORIGIN"
G remote add origin "$ORIGIN"; G push -q origin run/test 2>/dev/null
bash -c 'cd "$1" && "$2" state init --model m' _ "$RUN" "$CLI" >/dev/null
URL=https://github.com/acme/proj/pull/7
cat > "$TMP/gh-story.sh" <<SH
respond() {
  case "\$1 \$2" in
    "pr list") [[ -f "$TMP/open-pr" ]] && cat "$TMP/open-pr"; return 0 ;;
    "pr create") cat > "$TMP/pr-body"; echo "Creating pull request for \$6 into \$4"; echo "$URL" ;;
    *) return 1 ;;
  esac
}
SH
export FAKE_GH_SCENARIO="$TMP/gh-story.sh"
rm -f "$TMP/open-pr" "$TMP/pr-body"
done_cmd() { run /dev/null bash -c 'cd "$1" && shift && printf "Jira: PRAC-1\n\nBuilt it\n" | "$@"' _ "$RUN" "$CLI" story-done "$@"; }
on_origin() { git --git-dir="$ORIGIN" rev-parse -q --verify "refs/heads/$1" 2>/dev/null; }
PRS() { jq -sc '[.[] | select(.type == "pr")]' "$LOG"; }

G switch -q -c feature/PRAC-1
mkdir -p "$RUN/force-app/main/default/objects"; echo "<x/>" > "$RUN/force-app/main/default/objects/A.xml"
G add -A; G commit -qm "PRAC-1: upgrade object"
done_cmd PRAC-1 feature/PRAC-1 run/test "PRAC-1: Upgrade object"
expect "story-done opens a new PR" 0 "pull request opened into run/test"
check "story-done prints the PR URL last" '[[ "$(tail -1 <<<"$OUT")" == "$URL" ]]'
check "story-done pushed the branch" '[[ "$(on_origin feature/PRAC-1)" == "$(G rev-parse feature/PRAC-1)" ]]'
check "story-done sets the upstream" '[[ "$(G rev-parse --abbrev-ref feature/PRAC-1@{upstream})" == origin/feature/PRAC-1 ]]'
check "the PR goes into the integration branch with the title" 'grep -qF "gh pr create --base run/test --head feature/PRAC-1 --title PRAC-1: Upgrade object --body-file -" "$FAKE_GH_LOG"'
check "the PR body comes from stdin" '[[ "$(cat "$TMP/pr-body")" == "$(printf "Jira: PRAC-1\n\nBuilt it")" ]]'
check "story-done logs the pr event" '[[ "$(PRS | jq -c ".[0] | [.story, .url, .branch, .base, .head_sha, .stage]")" == "$(jq -nc --arg h "$(G rev-parse feature/PRAC-1)" "[\"PRAC-1\", \"$URL\", \"feature/PRAC-1\", \"run/test\", \$h, \"setup\"]")" ]]'

# Rebuilt on the same branch: the push updates the open PR, which is reused.
echo "$URL" > "$TMP/open-pr"; rm -f "$TMP/pr-body"
echo "<y/>" > "$RUN/force-app/main/default/objects/A.xml"; G commit -qam "PRAC-1: fix label"
done_cmd PRAC-1 feature/PRAC-1 run/test "PRAC-1: Upgrade object"
expect "story-done reuses the open PR" 0 "its open pull request is updated" "opened"
check "no new PR is created" '! grep -q "pr create" "$FAKE_GH_LOG" && [[ ! -f "$TMP/pr-body" ]]'
check "the push updated the branch" '[[ "$(on_origin feature/PRAC-1)" == "$(G rev-parse feature/PRAC-1)" ]]'
check "a second pr event has the new head" '[[ "$(PRS | jq -r "length, .[1].head_sha" | tr "\n" " ")" == "2 $(G rev-parse feature/PRAC-1) " ]]'
check "the reused URL is printed last" '[[ "$(tail -1 <<<"$OUT")" == "$URL" ]]'
rm -f "$TMP/open-pr"

# Never forced: a rewritten branch is not pushed.
G commit -q --amend -m "PRAC-1: fix label again"
done_cmd PRAC-1 feature/PRAC-1 run/test "PRAC-1: Upgrade object"
expect "a branch that needs a force-push fails" 4 "git push failed"
check "the remote branch is not overwritten" '[[ "$(on_origin feature/PRAC-1)" != "$(G rev-parse feature/PRAC-1)" ]]'
G reset -q --hard origin/feature/PRAC-1

# Refused branch names.
for b in main master run/test wip/PRAC-1 feature/; do
  done_cmd PRAC-1 "$b" run/test "PRAC-1: x"
  expect "story-done refuses the branch $b" 2 "refused"
done
check "nothing is pushed for a refused branch" '[[ -z "$(on_origin main)" && "$(PRS | jq length)" == 2 ]]'

# The commit must be the story's.
G switch -q -c feature/PRAC-2 run/test; echo z > "$RUN/z.txt"; G add z.txt; G commit -qm "work in progress"
done_cmd PRAC-2 feature/PRAC-2 run/test "PRAC-2: x"
expect "story-done needs a commit starting with the key" 2 "the commit is missing"
G commit -q --allow-empty -m "PRAC-20: another story"
done_cmd PRAC-2 feature/PRAC-2 run/test "PRAC-2: x"
expect "a longer key is not the story's commit" 2 "does not start with PRAC-2: PRAC-20: another story"
done_cmd PRAC-9 feature/PRAC-9 run/test "PRAC-9: x"
expect "a missing branch is a missing commit" 2 "no local branch feature/PRAC-9"
check "nothing is pushed without the commit" '[[ -z "$(on_origin feature/PRAC-2)" ]]'

# Files left in force-app on the checked-out branch.
G commit -q --allow-empty -m "PRAC-2 done"
mkdir -p "$RUN/force-app/main/default/classes"; echo "x" > "$RUN/force-app/main/default/classes/Left.cls"
echo "notes" > "$RUN/notes.txt"
done_cmd PRAC-2 feature/PRAC-2 run/test "PRAC-2: x"
expect "story-done refuses files left in force-app" 2 "force-app/main/default/classes/Left.cls" "notes.txt"
check "nothing is pushed with files left" '[[ -z "$(on_origin feature/PRAC-2)" ]]'
G switch -q feature/PRAC-1 2>/dev/null
done_cmd PRAC-2 feature/PRAC-2 run/test "PRAC-2: x"
expect "files left are not checked when the branch is not checked out" 0 "$URL"
rm -f "$RUN/force-app/main/default/classes/Left.cls" "$RUN/notes.txt"

# A push that fails: git's message and the command for the person.
G switch -q -c fix/BUG-1 run/test; G commit -q --allow-empty -m "BUG-1: fix"
G remote set-url origin "$TMP/no such remote.git"
done_cmd BUG-1 fix/BUG-1 feature/PRAC-1 "BUG-1: fix"
expect "a failed push exits 4" 4 "git push failed"
expect "a failed push gives the push command" 4 "push -u origin fix/BUG-1"
check "no pr event after a failed push" '[[ "$(PRS | jq length)" == 3 ]]'
G remote set-url origin "$ORIGIN"
done_cmd BUG-1 fix/BUG-1 feature/PRAC-1 "BUG-1: fix"
check "the base is logged as given" '[[ "$RC" == 0 && "$(PRS | jq -r ".[3].base")" == feature/PRAC-1 ]]'

done_cmd PRAC-1 feature/PRAC-1 run/test
expect "story-done needs four arguments" 2 "Usage: sf-adsd story-done"
export FAKE_GH_SCENARIO=/dev/null
