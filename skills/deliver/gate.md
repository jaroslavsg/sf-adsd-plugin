# Approval gate

Used after refine (gate 1), design (gate 2), build (gate 3), review and QA (gate 4) and the deploy check (gate 5). `sf-adsd` is the plugin's CLI (see the deliver skill); `git.branch` in `sf-adsd.json` is the integration branch. The gates keep these numbers in every edition (`gate3` is always the build gate); the person sees each gate's place in the run's edition: `sf-adsd stages gate <N>` prints it, for example `3 of 5` for the build gate in the full edition; the build edition has three gates and the plan edition two.

With `tracker files`, the Jira and Confluence steps and links below follow `tracker-files.md` in this folder. With `git.mode local`, "pull request" below means a local story branch: see "Local branches" at the end.

## Open the gate

1. `sf-adsd state stage-start gate<N>` (gate1 to gate5).
2. `sf-adsd state await gate`. This marks the person's next reply as a gate decision.
3. Send the gate message below, then stop and wait for the reply.

## The gate message

Keep it under 20 lines, in plain words:

```
**Approval <place> of <count>: <what to approve>**

Done: <3 to 5 short lines on what was produced>

Please check:
- <2 to 5 things to look at, each one thing a person can judge>

Links: <links as below>
Open: <open questions or items that need a person, or "nothing">

Reply **ok** to continue, or say what to change.
```

At gates 3 and 4 the last line is: Reply **ok** once you have merged them, or say what to change.

| Gate | What to approve | Please check | Links |
| --- | --- | --- | --- |
| 1 | the stories in Jira | each story is something the business asked for; nothing asked for is missing; each acceptance criterion can be checked; the existing configuration the work touches; the Jira history line (done issues read, customizations traced to issues, open issues that overlap) | Jira: `https://<jira.site>/issues/?jql=project%3D<KEY>%20AND%20issuetype%3DStory` and the epic |
| 2 | the technical design | each configuration-or-code choice has a reason that makes sense; nothing existing breaks; the test plan covers every story; the build order and branch plan: the data model and access story first, the pages and layouts story last, and which stories stack on which | the design page |
| 3 | one pull request per story, merged by the developer | list each PR from `sf-adsd prs build` in the build order of `.sf-adsd/design.md` (number, story, stacked on what): the data model story first, then the user stories, then the pages story. Ask them to review and merge in that order with **Create a merge commit** (squash or rebase would repeat an earlier story's changes in the stacked PRs); conflicts are theirs to resolve in GitHub; closing a PR without merging drops its story | the PRs, the Jira epic |
| 4 | the review and QA results, and the fix and docs PRs, merged by the developer | the QA results; each criterion marked "needs a person", with the steps to check it in the org; the "how it works" page; each fix and docs PR from `sf-adsd prs qa`, merged with **Create a merge commit** | the PRs, the Jira epic, both pages |
| 5 | the deploy check | the check-only deploy result, its org and test level ("not a clean-org check" when it ran on the run org); when it FAILED, the top errors in plain words, and that **changes** starts a fix round on `fix/<story key>` branches while **ok** accepts the result as it is; the run's totals (`sf-adsd status`); "ok" ends the run. The next step is for people to promote the integration branch to `main` themselves (the run opens no pull request into `main`) | the Jira epic, both pages |

## Release test level

At gate 2, 3 or 4 (gate 4 at the latest), when a `preexisting_test_failures` event was recorded (`jq -c 'select(.type == "preexisting_test_failures")' .sf-adsd/log/run.jsonl`) and `sf-adsd state get .release_tests.level` prints nothing, add this decision to the gate message, above "Reply ok":

```
Decision: these tests existed before the run and fail in <org>: <classes>. The release check
cannot pass with all local tests (RunLocalTests). Proposed: run only this run's own test classes
(RunSpecifiedTests). Reply ok to accept, or say which test level to use.
```

The gate's "ok" accepts it. Record it before the gate decision:

```bash
sf-adsd state test-level RunSpecifiedTests <<'EOF'
<the failing older classes, and that the person accepted at gate N>
EOF
```

(Give named classes as a second argument only if the person named them; with none, the release uses the run's own test classes.) If the person chooses RunLocalTests anyway, record `sf-adsd state test-level RunLocalTests`.

## Record the reply

The person's words are already in the run log (the prompt hook records every message), so these commands take no text.

- "ok", "yes", "approve" or the like: at gates 3 and 4, first "Merged pull requests" below; it may wait or return to the build stage instead. Then `sf-adsd state gate <N> approve`, `sf-adsd state stage-end gate<N> done`, and go to the next stage: `sf-adsd stages next gate<N>` (after the edition's last gate it prints `done`, in the deliver skill). In the plan edition, gate 2's "ok" ends the run: say that the stories and the design are ready to build, and how (a build edition run in this folder, or a person).
- Anything else that asks for a change: `sf-adsd state gate <N> changes`, then, with the person's words unchanged as the change request:
  - gate 1: `/sf-adsd:refine`; gate 2: `/sf-adsd:design`; gate 4: `/sf-adsd:qa`.
  - gate 3: the build stage again (`/sf-adsd:build` with the named story keys; it runs `sf-adsd state stage-start build`) on the stories' existing branches: its push updates their PRs.
  - gate 5: a fix round: build (`/sf-adsd:build` for the named problems, on `fix/` branches) → gate 3 → qa → gate 4 → release → gate 5. After a failed deploy check, pass the build the check's errors with the person's words: its Start case for a failed deploy check fixes them on one `fix/<story key>` branch for each story the errors touch. Errors that touch no story's components (org setup, a licence, org-wide coverage) are named to the person as needing a change outside the stories; no story is guessed for them.

  The stage ends by opening its gate again: the new round is counted.
- A question about the work: answer it briefly, run `sf-adsd state await gate` again, and ask for ok or changes.

## Merged pull requests (gates 3 and 4)

Gate 3 checks the build PRs (`build` below), gate 4 the fix and docs PRs (`qa`). `sf-adsd prs` leaves out stories already dropped, and keeps only the latest PR per branch prefix (`feature/`, `fix/`, `docs/`) and key: a story rebuilt on `feature/<KEY>-2`, or a fix redone on `fix/<key>-2`, replaces the earlier PR. For a `fix/` PR the `pr` event's `story` holds the bug or finding key (the story key for a sync-deploy fix), and for a `docs/` PR the epic key.

1. `sf-adsd prs build` (or `qa`). One line per PR: `MERGED`, `OPEN` or `CLOSED`, the story, the URL, and `(conflict)` when GitHub shows one. Exit 3: tell the person GitHub could not read the PR on the `UNKNOWN` line (or the run log could not be read), run `sf-adsd state await gate`, and wait. No `sf-adsd state gate` call: this is not a new round.
2. **Closed PRs first**, whatever the exit code. A PR's branch is in its latest `pr` event: `jq -rs --arg u '<url>' '[.[] | select(.type == "pr" and .url == $u)] | last // empty | .branch // ""' .sf-adsd/log/run.jsonl`.
   - A closed `feature/` PR drops its story from the run. Name the stories that depend on it (`depends on` in `.sf-adsd/design.md`, and the stories that depend on those). For a dependant whose PR is **merged**, warn that its work is in the integration branch while the story it needs is dropped. Ask in one question (`sf-adsd state await question`): for each open dependant, drop it too or rebuild it on a new branch from its base without the dropped story; for each merged one, what to do. Tell the developer to close the PRs of dependants being dropped.
   - For each dropped story: `sf-adsd state event story_dropped '{"story":"<KEY>","gate":3}'`, move it to To Do in Jira (`transitionJiraIssue` with `targetStatus: {"name": "To Do"}`) and comment that its PR was closed without merging (`addOrEditJiraIssueComment`). Dropped stories leave `sf-adsd prs`, so they are handled once.
   - Stories to rebuild: `sf-adsd state gate 3 changes`, then the build stage for them (`/sf-adsd:build` with their keys). Whatever their PR state, each goes on a new branch `feature/<KEY>-2` (then `-3`) from its base without the dropped story (normally the integration branch; a dependant of another rebuilt story stacks on that story's new branch), with a new PR whose body names the PR it replaces. List the old PRs the developer must close without merging (number and story), since their branches carry the dropped story's commits. The build stage ends by opening gate 3 again, which runs its steps from the start.
   - A closed `fix/` or `docs/` PR leaves its bug, finding or docs update open: say so, add it to the open items in `.sf-adsd/qa.md` if it is not there yet, and list it under "Open" at this gate. It stays listed until a later "changes" round fixes it again on `fix/<key>-2`, whose PR replaces the closed one.
3. Then, if `sf-adsd prs` exits 1: tell the person which PRs are still open and which show a conflict (conflicts are theirs to resolve in GitHub), run `sf-adsd state await gate`, and wait. No `sf-adsd state gate` call: this is not a new round.
4. Run these as separate commands: `git switch <git.branch>`, then `git pull --ff-only`.
5. `sf-adsd pr-edits build` (or `qa`): it logs the developer's own commits on merged PRs as hand edits.
   - Exit 1 (commits not in the local repo): `git fetch origin` and run it once more. If it still fails, tell the person the hand edits on that PR could not be counted (most likely it was not merged with a merge commit) and go on.
   - Exit 3: as for `sf-adsd prs` exit 3 in step 1.
6. **Sync the run org** with what was merged: the files from `git diff --name-only --diff-filter=AMR <build base>..HEAD -- force-app` (build base: `sf-adsd state get .stages.build.base_sha`), deployed with the `platform-metadata-deploy` skill to `orgAlias`. Record it: `sf-adsd state event deploy '{"purpose":"sync","outcome":"<Succeeded|Failed>","files":<n>}'`. If it failed, tell the person the top errors in plain words, then fix them without leaving the gate: for each story the errors touch, the developer agent (as in the build skill) on a new branch `fix/<story key>` from the integration branch (`-2`, `-3` if it exists), pushed with a PR and logged as a `pr` event with the story key as `story`, as the build skill does. Then send this gate's message again with the fix PRs (`sf-adsd state await gate`; no `state gate` call: the person did not ask for a change).

## Local branches (git.mode local)

Nothing is pushed and GitHub is not used: each story, fix and docs update is a branch in the run folder, logged with `url` `local:<branch>`. `sf-adsd prs` and `sf-adsd pr-edits` read these branches from git: **MERGED** when the branch's head is in the integration branch, **OPEN** while it is not, **CLOSED** when the branch was deleted unmerged (its story is dropped, as for a closed pull request). There is no conflict check: a conflict shows when the person merges.

- At gates 3 and 4, list the branches (not pull requests) in the same order, and ask the person to review each (`git log -p <integration branch>..<branch>`) and merge it into the integration branch themselves, in that order, with a merge commit: `git switch <git.branch>`, then `git merge --no-ff <branch>` for each, in a terminal in this folder. Deleting an unmerged branch (`git branch -D <branch>`) drops its story. The last line is: Reply **ok** once you have merged them, or say what to change.
- Skip every `git pull --ff-only` and `git fetch origin`: the integration branch is local and already holds the merges.
- Never merge a branch yourself, and never push.
