---
name: qa
description: Review and QA stage of the sf-adsd process. Runs on the integration branch after the build PRs are merged at gate 3. Has sf-reviewer review the merged work, fixes high findings on fix/ branches with pull requests, has sf-qa check every acceptance criterion (technical stories included, dropped stories left out), fixes bugs once the same way, has sf-tech-writer write the docs on a docs/ branch with a pull request, then opens approval gate 4. Use from the deliver skill, or to redo QA with the person's changes.
argument-hint: "[change request]"
---

# Review and QA

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config. `git.branch` is the integration branch: gate 3's merges are in it, and every fix and the docs update reach it only through a pull request that the developer merges at gate 4. Never merge a PR and never push the integration branch.

What the agents need:

- the build stage's start commit: `sf-adsd state get .stages.build.base_sha`;
- the epic key and the user story keys from `.sf-adsd/stories.md`, and the two technical story keys from the `technical_stories:` line of `.sf-adsd/design.md` (its summaries start with `Technical:`);
- the dropped stories, whose PR was closed without merging: `jq -r 'select(.type=="story_dropped") | .story' .sf-adsd/log/run.jsonl`. Their work is not in the integration branch: the agents leave them out.

**Fixes** go through "Fix branches" in the build skill (`skills/build/SKILL.md` in the folder `sf-adsd root` prints): one `fix/<key>` branch from the integration branch per key, the developer agent commits there, then the push, a PR into `git.branch` titled `<bug or story key>: fix <what was fixed, in a few words>`, and a `pr` event whose `story` is the bug or finding key. A key whose fix PR is still OPEN is fixed on that PR, which updates; `fix/<key>-2` (`-3`) only after MERGED or CLOSED. A bug fix for a story with an open fix branch stacks on it ("Merge after #<n>"). It returns here with the PR links; the qa stage goes on. Each fix is deployed to the run org by its developer agent, but reaches the integration branch only when its PR is merged.

## Steps

1. `sf-adsd state stage-start qa`. `git switch <git.branch>` and `git pull --ff-only`, so the run folder holds what was merged at gate 3.

   **Open fix PRs.** On a re-run (a gate 4 "changes" round, or a resume), fixes from earlier rounds may still be in open PRs: in the run org, not in the integration branch. Run `sf-adsd prs qa` and keep its `OPEN` lines (`fix/` PRs, with the bug or finding key): these are the open fix PRs, passed to the reviewer and QA below so that findings and bugs already being fixed are not reported or fixed again. Exit 1 only means some are open; exit 3: say GitHub could not read a PR and go on.

   If a change request was given (the person's words at gate 4), find the stories and layers it touches and fix each story on its `fix/<story key>` branch ("Fix branches" above, with the change request word for word): a story whose fix PR is still open is fixed on that PR. A change to the pages or the project notes goes to the tech writer in step 6 instead. Review and QA below then cover the change.
2. **Review.** Dispatch `sf-reviewer` with the epic, user story and technical story keys, the dropped stories, the open fix PRs (step 1), the design page URL, `.sf-adsd/customizations.md`, the config, the integration branch and the build's start commit. It reviews `<build base>..HEAD` on the integration branch. Record its events.
3. **High findings.** For each story with a high finding, fix it on `fix/<story key>` ("Fix branches" above) with the findings for that story. Record the developer agent's events.
4. **QA.** Dispatch `sf-qa` with the epic, user story and technical story keys, the dropped stories, the open fix PRs (step 1), the design page URL, the config and the run's own test classes (`sf-adsd test-classes`). Record its events (one `ac_result` per criterion, `defect` per bug, `tests`).
5. **Bugs, once.** For each bug, fix it on `fix/<bug key>` ("Fix branches" above) with the bug. Then dispatch `sf-qa` again for those stories only and record its events: the fixes are in the run org, not yet in the integration branch, so it checks them in the org. Bugs still open after this round go to gate 4 as open items.
6. **Docs, on `docs/<EPIC>`** (`<EPIC>` is the epic key). The docs PR: `jq -rs --arg e '<EPIC>' '[.[] | select(.type == "pr" and .story == $e and (.branch // "" | startswith("docs/")))] | last // empty | "\(.url) \(.branch)"' .sf-adsd/log/run.jsonl`, its state `gh pr view <url> --json state --jq .state`.
   - No docs PR in the run log: check GitHub first (a qa run that stopped after opening it): `gh pr list --head docs/<EPIC> --state all --json url,state --jq '.[0]'`. If it prints a PR (not empty or `null`), log the missing event (`sf-adsd state event pr` as below, `head_sha` from `gh pr view <url> --json headRefOid --jq .headRefOid`) and go on by its state below. If not: `git switch <git.branch>`, `git pull --ff-only`, `git switch -c docs/<EPIC>`; if the branch already exists (a qa run that stopped part-way), `git switch docs/<EPIC>` instead.
   - OPEN (a gate 4 "changes" round): `git switch <its branch>` and `git pull --ff-only`, so the PR updates.
   - MERGED or CLOSED: a new branch from the integration branch, `docs/<EPIC>-2` (`-3` when `-2` is in the run log), created as above.

   Dispatch `sf-tech-writer` with the epic, user story and technical story keys, the dropped stories, the design page URL, the config, the run's Confluence space and parent page id (`sf-adsd state get .confluence.space`, `sf-adsd state get .confluence.parent_page_id`; if the id is empty, tell the writer there is no parent page), the docs branch (checked out: it commits `docs/project-notes.md` there), the build's start commit, the plugin root, the QA results and any change request for the pages or notes. Record its events. Then, when `git log --oneline <git.branch>..<docs branch>` shows its commit:

   ```bash
   git push -u origin docs/<EPIC>
   git log -1 --format=%H docs/<EPIC>
   gh pr create --base <git.branch> --head docs/<EPIC> --title '<EPIC>: update project notes' --body-file - <<'EOF'
   Jira: https://<jira.site>/browse/<EPIC>

   What changed: <the notes' sections updated, in a few lines>
   Pages: <how-it-works page URL>, <design page URL>
   EOF
   sf-adsd state event pr '{"story":"<EPIC>","url":"<url>","branch":"docs/<EPIC>","base":"<git.branch>","head_sha":"<sha>"}'
   ```

   Read the branch the docs went on wherever this says `docs/<EPIC>`. For an OPEN PR, push with `git push origin <its branch>` and log a new `pr` event with the same URL and the new `head_sha`, without `gh pr create`. With no commit (nothing in the notes changed), open no PR and say so at the gate. Then `git switch <git.branch>`.
7. **Count from the events.** Run `sf-adsd ac`: it counts the recorded `ac_result` events, the latest result per criterion, and shows dropped stories apart. Use its numbers in `.sf-adsd/qa.md` and at gate 4, never the counts in an agent's text. If the agent's text says otherwise, say in one line that its summary was off and the events were used. If a criterion of a story that is not dropped has no `ac_result` event, ask `sf-qa` for it before the gate.
8. Save the findings, the AC results (with the counts from step 7), the `needs_person` list, the open bugs, the dropped stories and the fix and docs PRs (`sf-adsd prs qa`) to `.sf-adsd/qa.md`.
9. `sf-adsd state stage-end qa done`.
10. Open gate 4 (read `skills/deliver/gate.md` in the folder `sf-adsd root` prints; the gate starts stage `gate4`). List each fix and docs PR from `sf-adsd prs qa` for the developer to review and merge, and every `needs-person` criterion with its steps, so the person can check them in the org before replying. Name the dropped stories apart: their criteria were not checked. If the review or QA found tests from before the run that fail (a `preexisting_test_failures` event, or a `tests` event with `failed_existing`) and no release test level is recorded yet, gate 4 carries that decision ("Release test level" in `gate.md`): the release then uses the agreed level instead of failing. In the test results, say which failures are in the run's own classes and which in older ones.
