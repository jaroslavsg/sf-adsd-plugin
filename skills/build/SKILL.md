---
name: build
description: Build stage of the sf-adsd process. Builds the approved stories in the design's build order, each on its own feature/<KEY> branch from the integration branch (or stacked on the story it depends on), sending each layer to sf-config-dev, sf-apex-dev or sf-lwc-dev, which deploy to the run org, test and commit. Pushes each branch with a pull request into the integration branch, then opens approval gate 3. Use from the deliver skill, to resume a build, to rebuild stories after gate 3, or to fix bugs, review findings and failed deploys on fix/ branches.
argument-hint: "[story keys to rebuild, or bug and finding keys to fix]"
---

# Build

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config. `git.branch` is the integration branch: every story is built on its own branch and reaches the integration branch only through a pull request that the developer merges at gate 3. Never merge a PR and never push the integration branch.

The run log is `.sf-adsd/log/run.jsonl`. A story's latest PR and its branch: `jq -rs --arg s '<KEY>' '[.[] | select(.type == "pr" and .story == $s and (.branch // "" | startswith("feature/")))] | last // empty | "\(.url) \(.branch)"' .sf-adsd/log/run.jsonl`. Its state: `gh pr view <url> --json state --jq .state`. A story is dropped when the log has a `story_dropped` event for it.

## Start

1. `sf-adsd state stage-start build` (also for a gate 3 "changes" round and a gate 5 fix round: the build keeps its first start commit). Skip it when qa or a gate uses only "Fix branches" below.
2. Read `.sf-adsd/design.md`: the design page URL, the `technical_stories` line, the build order (`key | layers | main object | components | depends on | design sections`, the data-model story first and the pages story last) and the `## Branch plan`.
3. What to build:
   - no keys given: every story in the build order (a first build, or a resume);
   - story keys, with the person's words as the change request (gate 3 "changes", or stories to rebuild after a PR was closed): "Changes after gate 3" below;
   - bug or finding keys (a gate 5 fix round): "Fix branches" below.

## Each story, in build order

1. **The story's branch** is `feature/<KEY>`. **Resume:** a story counts as built when its branch has a PR on GitHub, not when a commit is on the current branch: `gh pr list --head feature/<KEY> --state all --json url --jq '.[0].url'` (all states, so a PR the developer already merged counts). If it prints a URL, skip the story; if the run log has no `pr` event with that URL (`jq -s --arg u '<url>' 'any(.[]; .type == "pr" and .url == $u)' .sf-adsd/log/run.jsonl` prints `false`), log one first (step 6, with `head_sha` from `gh pr view <url> --json headRefOid --jq .headRefOid`).
2. **The base.** `git switch <git.branch>` and `git pull --ff-only`. Then from `depends on`, leaving out dependencies that are dropped or whose PR is MERGED (already in the integration branch):
   - none left: the base is `<git.branch>`;
   - one: the base is that story's branch (its latest PR's branch);
   - several (usually the pages story): the base is the first one's branch, and after creating the branch, `git merge --no-edit <branch>` each of the others into it. If a merge stops on a conflict, stop and tell the person: the design's shared-file check should have prevented it.

   This gives the `## Branch plan` of the design, except where a dependency was merged or dropped since. Create the branch: `git switch -c feature/<KEY> <base>`. If it already exists (a build that stopped part-way), `git switch feature/<KEY>` instead, and skip to step 5 when `git log --oneline -5` already shows a commit starting with the story key.
3. **Dispatch** the developer agents, one layer at a time, in the order of the story's `layers`, and wait for each:
   - `config` → `sf-config-dev`
   - `apex` → `sf-apex-dev`
   - `lwc` → `sf-lwc-dev`

   Give it: the story key, the design page URL, the config, the story's branch (checked out: it commits there), and on a rebuild the change request word for word.

   **Grouped config dispatch.** Consecutive stories whose only layer is `config`, with the same main object and at most one dependency left in step 2, go to **one** `sf-config-dev` dispatch, in build order (each agent start reads the design, the guideline and the org again, 100k to 190k tokens, so this saves starts). Instead of creating the branches yourself, give it the branch plan: one line per story, `<KEY> → feature/<KEY> → <base>`, the base worked out as in step 2 (it may be the branch of an earlier story in the group). The agent creates and switches to exactly those branches, in order, and commits each story on its own branch. Then do steps 5 and 6 for each story of the group.
4. **After each agent:** record its events (`sf-adsd state events`, as in the deliver skill). If it returned `needs-input`, follow "Questions to the person" in the deliver skill and dispatch it again (for a group, with the stories not yet committed and their part of the branch plan). If `blocked`, stop and tell the person. If it recorded `check_blocked` because the run user lacked access, tell the person in one line: the data-model story should have given that access, and the criterion is checked again in QA.
5. **Check the commit:** `git log --oneline -5 feature/<KEY>` shows the story's commit, its message starting with the story key. `git status --short` must show no changed tracked files before the next switch; if it does, stop and tell the person what was left uncommitted.
6. **Push and open the PR:**

   ```bash
   git push -u origin feature/<KEY>
   git log -1 --format=%H feature/<KEY>
   gh pr create --base <git.branch> --head feature/<KEY> --title '<KEY>: <summary>' --body-file - <<'EOF'
   Jira: https://<jira.site>/browse/<KEY>

   What was built: <components, in a few lines>
   How it was tested: <the agent's checks: AC ids with their evidence, tests run>
   Merge after #<n>, #<m>
   EOF
   ```

   The second command prints the pushed commit (`head_sha`). The title is the Jira summary (leave out any `'`). Write the "Merge after" line only for a stacked story: the PR numbers (the number at the end of the URL) of every story in its base and merges from step 2. `gh pr create` prints the PR's URL; if it says a PR for the branch exists, get the URL with the `gh pr list --head` command in step 1. Then log it:

   ```bash
   sf-adsd state event pr '{"story":"<KEY>","url":"<url>","branch":"feature/<KEY>","base":"<base branch>","head_sha":"<sha>"}'
   ```

   `base` is the branch from step 2 the story's branch was created from.
7. Tell the person one line per finished story: key, summary, PR link. Nothing more.

## Changes after gate 3

For each named story, in build order, with the change request word for word, find its latest PR (top of this skill) and its state:

- **OPEN:** rebuild on its existing branch, so the PR updates. `git switch <branch>` and `git pull --ff-only` (it takes in commits the developer pushed to the PR). Dispatch the agents for the layers the change touches (step 3); they commit on the branch. `git push origin feature/<KEY>` (or the `-2` branch the PR is on), then `git log -1 --format=%H <branch>`, and log a new `pr` event with the same story, URL, branch and base and the new `head_sha`.
- **CLOSED** (rebuilt after gate 3, instead of dropping it) **or MERGED:** build it again as in "Each story" on a new branch `feature/<KEY>-2` (`-3` when `-2` is in the run log), with a new PR: read `feature/<KEY>-2` wherever that section says `feature/<KEY>`. Its base comes from step 2 (dropped dependencies left out, so usually the integration branch). Log the `pr` event with the same `story` key and the new branch: it replaces the earlier PR in `sf-adsd prs`.

## Fix branches

For bugs and review findings (a gate 5 fix round, or the qa stage) and for a failed sync deploy at gate 3 or 4. One branch per key, from the integration branch (a bug fix may stack on its story's open fix branch):

1. `<key>` is the bug key for a bug, and the story key for a review finding or a failed sync deploy. The key's latest fix PR and its branch: `jq -rs --arg k '<key>' '[.[] | select(.type == "pr" and .story == $k and (.branch // "" | startswith("fix/")))] | last // empty | "\(.url) \(.branch)"' .sf-adsd/log/run.jsonl`, its state `gh pr view <url> --json state --jq .state`.
   - **OPEN:** fix it on that PR, so it updates instead of being repeated. `git switch <its branch>` and `git pull --ff-only` (it takes in commits the developer pushed to the PR). Dispatch the developer agent as in step 3 below; it commits on the branch. `git push origin fix/<key>` (or the `-2` branch the PR is on), `git log -1 --format=%H <its branch>`, and log a new `pr` event with the same story, URL, branch and base and the new `head_sha` (step 5). No new PR: go on with step 6.
   - **None:** the branch is `fix/<key>`. **MERGED or CLOSED:** `fix/<key>-2` (`-3` when `-2` is in the run log): a `-N` branch only after MERGED or CLOSED.
2. **The base.** `git switch <git.branch>` and `git pull --ff-only`. The base is `<git.branch>`, except for a bug whose story has an OPEN fix PR (the story key's latest fix PR, found as in step 1): the bug fix stacks on that branch, so its deploy to the run org keeps the story's other fix. Create the branch: `git switch -c fix/<key> <git.branch>`, or for a stacked bug fix `git switch -c fix/<bug key> fix/<story key>` (the story's fix branch, `-2` if the PR is on one). If the branch already exists (a fix that stopped part-way), `git switch fix/<key>` instead.
3. Dispatch the developer agent for the story's layer, as in step 3 above, with the bug, the findings for that story or the deploy errors; it commits on the branch. One key at a time. Record its events as in step 4.
4. `git push -u origin fix/<key>`, `git log -1 --format=%H fix/<key>`, then `gh pr create --base <git.branch> --head fix/<key>` with the title `<key>: fix <what was fixed, in a few words>` and a body as in step 6: the Jira link of the bug or story, what was fixed, how it was tested, and for a stacked bug fix `Merge after #<n>` (the number at the end of the story's fix PR URL).
5. `sf-adsd state event pr '{"story":"<key>","url":"<url>","branch":"fix/<key>","base":"<base branch>","head_sha":"<sha>"}'`: `story` holds the bug or finding key, `base` the branch from step 2.
6. Called from qa or a gate for fix branches only: `git switch <git.branch>` and return to the caller with the PR links. Do not run "End": no build stage was started, and the caller goes on with its own stage or gate.

## End

Only in the build stage (started in "Start", including a gate 5 fix round); never when qa or a gate used only "Fix branches".

1. `git switch <git.branch>`, so the run folder is back on the integration branch.
2. `sf-adsd state stage-end build done`.
3. Open gate 3 (read `skills/deliver/gate.md` in the folder `sf-adsd root` prints; the gate starts stage `gate3`). It lists each PR from `sf-adsd prs build` in build order for the developer to review and merge.
