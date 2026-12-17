# Skills: frontmatter, the orchestrator's coverage of the process, and agent wiring.
for s in deliver refine design build qa release status setup; do
  f="$PLUGIN/skills/$s/SKILL.md"
  check "skill $s exists" '[[ -f "$f" ]]'
  [[ -f "$f" ]] || continue
  check "skill $s name matches its folder" 'sed -n "2,8p" "$f" | grep -qx "name: $s"'
  check "skill $s has a description" 'sed -n "2,8p" "$f" | grep -q "^description: ."'
done
D="$(cat "$PLUGIN"/skills/deliver/*.md 2>/dev/null)"
for st in setup refine gate1 design gate2 build gate3 qa gate4 release gate5 done; do
  check "deliver covers stage $st" 'grep -qw "$st" <<<"$D"'
done
G="$PLUGIN/skills/deliver/gate.md"
for t in "of 5" "sf-adsd prs" "sf-adsd pr-edits" "story_dropped" "git pull --ff-only" 'purpose":"sync'; do
  check "the gate procedure contains: $t" 'grep -qF -- "$t" "$G"'
done
for t in "sf-adsd state confluence" "getConfluenceSpace" "createConfluenceContent"; do
  check "deliver contains: $t" 'grep -qF -- "$t" "$PLUGIN/skills/deliver/SKILL.md"'
done
check "deliver and the gate procedure name five gates, not three" '! grep -qiF -e "of 3" -e "three approval" "$PLUGIN/skills/deliver/SKILL.md" "$G"'
check "the gate procedure marks the gate as awaited" 'grep -q "state await gate" "$PLUGIN/skills/deliver/gate.md"'
check "the gate procedure records the decision" 'grep -q "state gate" "$PLUGIN/skills/deliver/gate.md"'
check "deliver initialises the run with the model" 'grep -q "state init --model" "$PLUGIN/skills/deliver/SKILL.md"'
check "deliver logs questions before asking" 'grep -q "state await question" "$PLUGIN/skills/deliver/SKILL.md"'
wire() { grep -q "$2" "$PLUGIN/skills/$1/SKILL.md" 2>/dev/null; }
check "refine uses sf-analyst" 'wire refine sf-analyst'
check "design uses sf-architect" 'wire design sf-architect'
check "build uses the three developers" 'wire build sf-config-dev && wire build sf-apex-dev && wire build sf-lwc-dev'
check "qa uses reviewer, qa and writer" 'wire qa sf-reviewer && wire qa sf-qa && wire qa sf-tech-writer'
check "release records the deploy check" 'wire release "event deploy_check"'
R="$PLUGIN/skills/release/SKILL.md"
for t in "git switch <git.branch>" "git pull --ff-only" "gate5" "git diff --name-only --diff-filter=AMR" ".stages.build.base_sha" "sf-adsd state stage-end release done"; do
  check "the release skill contains: $t" 'grep -qF -- "$t" "$R"'
done
check "release pushes nothing and opens no PR" '! grep -qF -e "git push" -e "gh pr create" -e "--base main" -e "state event pr" "$R"'
check "release leaves tokens and the done stage to deliver" '! grep -qF -e "sf-adsd tokens" -e "stage-start done" -e "/sf-adsd:status" "$R"'
check "release has no chained git commands" '! grep -qF "&&" "$R"'
check "gate 5 says people promote the integration branch to main" 'grep -F "| 5 |" "$G" | grep -qF "promote"'
check "setup keeps run files out of git and commits nothing" 'grep -qF ".git/info/exclude" "$PLUGIN/skills/setup/SKILL.md" && ! grep -qF -e "git commit" -e "git push" "$PLUGIN/skills/setup/SKILL.md"'
check "setup asks no Confluence space question" '! grep -qF -e "confluence.spaceKey" -e "spaceKey" "$PLUGIN/skills/setup/SKILL.md"'
check "setup excludes settings.json only when untracked" 'grep -qF "git ls-files --error-unmatch .claude/settings.json" "$PLUGIN/skills/setup/SKILL.md"'
check "setup describes git.branch as the integration branch" 'grep -qF "integration branch" "$PLUGIN/skills/setup/SKILL.md"'
check "status skill names the new status lines" 'grep -qF "Gate rounds" "$PLUGIN/skills/status/SKILL.md" && grep -qF "Sync deploys after merges" "$PLUGIN/skills/status/SKILL.md"'
check "hand edits are measured at turn ends" '[[ "$(jq -r ".hooks.Stop[0].hooks[0].command" "$PLUGIN/hooks/hooks.json")" == *"hook stop" ]]'
check "no skill counts hand edits itself" '! grep -rq "hand-edits" "$PLUGIN/skills"'
check "no skill names a server-prefixed tool" '! grep -rq "mcp__" "$PLUGIN/skills"'
body() { awk 'f >= 2; /^---$/ { f++ }' "$PLUGIN/skills/$1/SKILL.md"; }
check "skills call the CLI by name, not through command substitution" '! grep -rq "\$(cat .sf-adsd/cli-path)" "$PLUGIN/skills"'
check "deliver records agent events in one call from stdin" 'grep -q "sf-adsd state events <<" "$PLUGIN/skills/deliver/SKILL.md"'
check "no skill puts the person's free text in shell quotes" '! grep -rq "\"<their words>\"\|\"<the question>\"" "$PLUGIN/skills"'
check "qa uses the gate 4 change request" 'body qa | grep -q "change request" && body qa | grep -qF "gate 4"'
check "setup writes settings with the CLI, which merges rule lists" 'grep -q "sf-adsd\" settings\|sf-adsd settings" "$PLUGIN/skills/setup/SKILL.md" && ! grep -q "jq -s" "$PLUGIN/skills/setup/SKILL.md"'
check "the analyst reuses issues a stopped run already created" 'grep -q "labels = sf-adsd" "$PLUGIN/agents/sf-analyst.md"'
check "QA reuses bugs a stopped run already filed" 'grep -q "labels = sf-adsd" "$PLUGIN/agents/sf-qa.md"'
check "install steps use project scope" 'grep -q -- "--scope project" "$PLUGIN/README.md" && grep -q -- "--scope project" "$PLUGIN/docs/run-preparer.md" && ! grep -rq "/plugin install sf-adsd --marketplace" "$PLUGIN/README.md" "$PLUGIN/docs"'
check "refine renames the run's parent page after the epic" 'grep -q "updateConfluenceContent" "$PLUGIN/skills/refine/SKILL.md"'
check "refine passes the space and parent page id to the analyst" 'grep -q "confluence.space" "$PLUGIN/skills/refine/SKILL.md" && grep -q "confluence.parent_page_id" "$PLUGIN/skills/refine/SKILL.md"'
check "refine reads the parent page before renaming and keeps its body" 'grep -q "getConfluenceContent" "$PLUGIN/skills/refine/SKILL.md" && grep -q "snapshotToken" "$PLUGIN/skills/refine/SKILL.md" && grep -q "send no body" "$PLUGIN/skills/refine/SKILL.md"'
check "refine skips the rename when there is no parent page" 'grep -q "no parent page" "$PLUGIN/skills/refine/SKILL.md" && grep -q "skip the rename" "$PLUGIN/skills/refine/SKILL.md"'
check "design writes a branch plan for gate 2" 'grep -q "branch plan" "$PLUGIN/skills/design/SKILL.md"'
check "design passes the parent page id to the architect" 'grep -q "confluence.parent_page_id" "$PLUGIN/skills/design/SKILL.md"'
check "design checks that independent stories do not share a component" 'grep -q "depends on" "$PLUGIN/skills/design/SKILL.md" && grep -q "components" "$PLUGIN/skills/design/SKILL.md"'
# Build: each story on its own branch from the integration branch (or stacked on its dependency), with a PR into it.
B="$PLUGIN/skills/build/SKILL.md"
for t in "feature/<KEY>" "git switch -c feature/<KEY>" "git merge --no-edit" "sf-adsd story-done" "gh pr list --head" "state event pr" "fix/<key>" "gate3"; do
  check "the build skill contains: $t" 'grep -qF -- "$t" "$B"'
done
check "no build file opens a PR into main" '! grep -qF -- "--base main" "$B" "$PLUGIN/agents/sf-config-dev.md" "$PLUGIN/agents/sf-apex-dev.md" "$PLUGIN/agents/sf-lwc-dev.md"'
check "the build skill reads the branch plan from the design" 'grep -qF "## Branch plan" "$B"'
check "the build skill no longer puts access first or names a run/ branch" '! grep -qiF -e "access first" -e "run/" "$B"'
check "the build skill pushes, opens and logs each story PR with story-done" 'grep -qF "sf-adsd story-done <KEY> feature/<KEY> <base branch>" "$B"'
check "fix branches called from qa or a gate return to the caller without ending the build stage" 'grep -qF "return to the caller" "$B" && grep -qF "Only in the build stage" "$B"'
# Review & QA: fixes on fix/ branches and the notes on a docs/ branch, each with a PR into the integration branch; gate 4 follows.
Q="$PLUGIN/skills/qa/SKILL.md"
for t in "fix/" "docs/" "story_dropped" "gate4" "Fix branches" "git switch -c docs/<EPIC>" "sf-adsd story-done <EPIC> docs/<EPIC>" "state event pr" "technical_stories" "stage-end qa done"; do
  check "the qa skill contains: $t" 'grep -qF -- "$t" "$Q"'
done
check "no qa file opens a PR into main or names a run/ branch" '! grep -qF -e "--base main" -e "run/" "$Q" "$PLUGIN/agents/sf-reviewer.md" "$PLUGIN/agents/sf-qa.md" "$PLUGIN/agents/sf-tech-writer.md"'
check "qa opens gate 4, not gate 3" 'grep -qF "Open gate 4" "$Q" && ! grep -qF "Open gate 3" "$Q"'
# Ruling P: an OPEN fix PR is updated in place; qa passes the open fix PRs on, so their findings are not fixed twice.
check "fix branches update an open fix PR in place" 'grep -qF "sf-adsd story-done <key> <its branch>" "$B" && grep -qF "only after MERGED or CLOSED" "$B"'
check "qa passes the open fix PRs to the reviewer and QA" 'grep -qF "open fix PRs" "$Q" && grep -qF "open fix PRs" "$PLUGIN/agents/sf-reviewer.md" && grep -qF "open fix PRs" "$PLUGIN/agents/sf-qa.md"'
# Ruling Q: a bug fix stacks on its story's open fix branch.
check "a bug fix stacks on its story's open fix branch" 'grep -qF "git switch -c <fix branch> <open fix branch>" "$B" && grep -qF "Merge after #<n>" "$B"'
check "qa finds a docs PR on GitHub before creating one" 'grep -qF "gh pr list --head docs/<EPIC> --state all" "$Q"'
check "run-log branch filters tolerate events without a branch" '! grep -qF "(.branch | startswith" "$B" "$Q" && grep -qF "(.branch // \"\" | startswith(\"fix/\"))" "$B"'
check "release records its question when nothing changed under force-app" 'grep -qF "nothing changed under \`force-app\`" "$R" && grep -F "nothing changed under" "$R" | grep -qF "sf-adsd state await question" && grep -F "nothing changed under" "$R" | grep -qF "all of \`force-app\`"'
check "release stops without stash, reset or force when git refuses" 'grep -qF "do not stash, reset or force" "$R"'
check "setup finds the exclude file with git rev-parse and ends it with a newline" 'grep -qF "git rev-parse --git-path info/exclude" "$PLUGIN/skills/setup/SKILL.md" && grep -qF "ends with a newline" "$PLUGIN/skills/setup/SKILL.md"'
# Final review fixes.
# A dependant of a dropped story is rebuilt on a new branch from a base without the dropped story, whatever its PR state.
check "build rebuilds a dependant of a dropped story on a new branch whatever its PR state" 'grep -qF "whatever its PR state" "$B" && grep -qF "Replaces #<old> — close it without merging" "$B"'
check "gate.md rebuilds dependants from a base without the dropped story and lists the PRs to close" 'grep -qF "from its base without the dropped story" "$G" && grep -qF "old PRs" "$G" && ! grep -qF "from the integration branch, with a new PR" "$G"'
check "a reopened gate 3 runs its steps from the start" '! grep -qF "steps 3 to 5 run then" "$G" && grep -qF "runs its steps from the start" "$G"'
# The clean check covers tracked and untracked files under force-app only, after every commit path.
check "build checks force-app for tracked and untracked leftovers on every commit path" '! grep -qF "no changed tracked files" "$B" && [[ "$(grep -cF "git status --short -- force-app" "$B")" -ge 3 ]]'
# One jq call finds a PR's branch, tolerating events without one.
check "gate.md finds a PR's branch with one jq call" '! grep -qF "| tail -1" "$G" && grep -qF "jq -rs --arg u" "$G" && grep -qF ".branch // \"\"" "$G"'
# A failed deploy check goes to gate 5 first: a person sees the errors before any fix round (Ruling F) starts on fix/<story key> branches.
F="$(grep -F "failed for any other reason" "$R")"
check "a failed deploy check ends the release as done and starts no fix round itself" '! grep -qF "stage-end release failed" "$R" && ! grep -qF "and start a fix round" "$R" && grep -qF "do not fix anything" <<<"$F"'
check "a failed deploy check opens gate 5 with the result, its errors and what changes and ok do" 'grep -qF "**FAILED**" <<<"$F" && grep -qF "top errors in plain words" <<<"$F" && grep -qF "fix/<story key>" <<<"$F" && grep -qF "build → gate 3 → qa → gate 4 → release → gate 5" <<<"$F" && grep -qF "accepts the result as it is" <<<"$F"'
check "gate 5 shows a failed deploy check and what changes and ok do" 'grep -F "| 5 |" "$G" | grep -qF "FAILED" && grep -F "| 5 |" "$G" | grep -qF "accepts the result as it is"'
check "a gate 5 fix round uses the build Start case for deploy-check errors and names errors no story owns" 'grep -F "  - gate 5:" "$G" | grep -qF "failed deploy check" && grep -F "  - gate 5:" "$G" | grep -qF "touch no story'"'"'s components" && sed -n "/^## Start/,/^## Each story/p" "$B" | grep -qF "touch no story'"'"'s components"'
check "build lists a failed deploy check among its Start cases" 'sed -n "/^## Start/,/^## Each story/p" "$B" | grep -qF "failed deploy check"'
# Ruling Q: a bug fix stacks on the story's latest open fix branch, whatever its key.
check "a bug fix stacks on the story's latest open fix branch of any key" 'grep -qF "latest open fix branch" "$B" && grep -qF "of any key" "$B"'
# Ruling Q, extended: the story's other bugs come from the run log's defect events (qa.md is written only after the fixes).
check "a bug fix finds the story's other bugs in the run log's defect events, not qa.md" 'grep -qF "select(.type == \"defect\" and .story == \$s)" "$B" && ! sed -n "/^## Fix branches/,/^## End/p" "$B" | grep -qF "qa.md"'
# A rebuild after a dropped dependency reads feature/<KEY>-2 in "Each story", so the resume check does not find the old PR.
check "a rebuild after a dropped dependency reads the -2 branch wherever Each story says feature/<KEY>" 'grep -F "**Depends on a dropped story**" "$B" | grep -qF "wherever"'
# Fix branches push, open the PR and log the event on the actual branch (fix/<key>-2 when that is the branch).
FB="$(sed -n "/^## Fix branches/,/^## End/p" "$B")"
check "fix branches push, open the PR and log on the actual branch" 'grep -qF "sf-adsd story-done <key> <fix branch>" <<<"$FB" && ! grep -qF "story-done <key> fix/<key>" <<<"$FB"'
check "gate.md has no chained git commands" '! grep -qF "&&" "$G"'
# 0.4.0: one command per finished story, Apex chains, warm resumes, build notes, design sections.
B="$PLUGIN/skills/build/SKILL.md"
for t in "sf-adsd story-done" "Apex chains" "Resume a warm agent" ".sf-adsd/build-notes.md" "design sections"; do
  check "build contains: $t" 'grep -qF -- "$t" "$B"'
done
check "build no longer pushes or opens PRs by hand" '! grep -qE "git push|gh pr create" "$B"'
check "qa opens the docs PR with story-done" 'grep -qF "sf-adsd story-done <EPIC>" "$PLUGIN/skills/qa/SKILL.md"'
check "design checks the design sections exist" 'grep -qF "sf-adsd design-section" "$PLUGIN/skills/design/SKILL.md"'
check "deliver suggests a fresh session for a new run" 'grep -qF "fresh session" "$PLUGIN/skills/deliver/SKILL.md"'
# 0.5.0: setup in a locked-down sandbox.
SU="$PLUGIN/skills/setup/SKILL.md"
check "setup excludes .sf-adsd/" 'grep -qF "\`.sf-adsd/\`" "$SU" && grep -F "info/exclude" "$SU" | grep -qF ".sf-adsd/"'
check "setup checks the branch after a switch" 'grep -qF "git branch --show-current" "$SU"'
check "setup gives the clone steps for a read-only .git" 'grep -qF "read-only" "$SU" && grep -qF "git clone" "$SU"'
check "setup names the shell for commands the person runs" 'grep -qF "Git Bash" "$SU"'
check "setup gives the settings fallback in a plain terminal" 'grep -qF "plain terminal" "$SU"'
SB="$PLUGIN/docs/sandbox.md"
check "docs/sandbox.md exists" '[[ -s "$SB" ]]'
check "docs/sandbox.md names the shell before each code block" '[[ "$(grep -c "^\`\`\`" "$SB")" -gt 0 ]] && awk "/^\`\`\`[a-z]/ { if (prev !~ /(Git Bash|PowerShell|sandbox shell|any shell)/) bad=1 } { if (\$0 !~ /^[[:space:]]*\$/) prev=\$0 } END { exit bad }" "$SB"'
for t in "core.autocrlf false" "--command" "gh auth token" "gh auth setup-git" "git reset origin/" ".sf-adsd/" "SSO"; do
  check "docs/sandbox.md contains: $t" 'grep -qF -- "$t" "$SB"'
done
check "docs/sandbox.md never uses -t with \$(gh auth token)" '! grep -qF "\$(gh auth token)" "$SB"'
check "the preparer guide says .sf-adsd/ is never committed" 'grep -qF ".sf-adsd/" "$PLUGIN/docs/run-preparer.md" && grep -qF "sandbox.md" "$PLUGIN/docs/run-preparer.md"'
# 0.6.0: editions.
TF="$PLUGIN/skills/deliver/tracker-files.md"
check "tracker-files.md exists" '[[ -s "$TF" ]]'
for t in "sf-adsd item add" "sf-adsd item list" "sf-adsd item status" "sf-adsd item comment" "sf-adsd item update" "sf-adsd page put" "sf-adsd page get" "sf-adsd item export" "jira_history" "Story: <KEY>"; do
  check "tracker-files.md maps: $t" 'grep -qF -- "$t" "$TF"'
done
DL="$PLUGIN/skills/deliver/SKILL.md"
check "deliver takes the stage order from sf-adsd stages" 'grep -qF "sf-adsd stages next" "$DL"'
check "deliver reads the edition" 'grep -qF "sf-adsd edition" "$DL"'
check "deliver has the intake stage" 'grep -qF "## intake" "$DL" && grep -qF "sf-adsd state stage-start intake" "$DL"'
check "deliver skips Atlassian with the files tracker" 'grep -qF "tracker files" "$DL"'
check "gate.md shows each gate's place in the edition" 'grep -qF "sf-adsd stages gate <N>" "$G" && grep -qF "Approval <place> of <count>" "$G"'
check "gate.md goes to the edition's next stage" 'grep -qF "sf-adsd stages next gate<N>" "$G"'
check "gate.md has the local branches procedure" 'grep -qF "## Local branches (git.mode local)" "$G" && grep -qF "git merge --no-ff <branch>" "$G"'
for s in build qa; do
  check "$s explains git.mode local" 'grep -qF "git.mode local" "$PLUGIN/skills/$s/SKILL.md" && grep -qF "local:<branch>" "$PLUGIN/skills/$s/SKILL.md"'
done
for s in refine design build qa; do
  check "$s follows tracker-files.md" 'grep -qF "tracker-files.md" "$PLUGIN/skills/$s/SKILL.md"'
done
check "qa exports the files tracker on the docs branch" 'grep -qF "sf-adsd item export docs/sf-adsd/<EPIC>" "$PLUGIN/skills/qa/SKILL.md"'
check "release does not pull in local git mode" 'grep -qF "git.mode local" "$PLUGIN/skills/release/SKILL.md"'
check "setup asks for the edition, tracker and git mode" 'for k in "\`edition\`" "\`tracker\`" "\`git.mode\`"; do grep -qF "| $k |" "$SU" || exit 1; done'
check "the run-folder template has the edition keys with their defaults" 'jq -e ".edition == \"full\" and .tracker == \"jira\" and .git.mode == \"pr\"" "$PLUGIN/templates/run-folder/sf-adsd.json" >/dev/null'
