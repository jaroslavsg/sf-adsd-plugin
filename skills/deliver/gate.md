# Approval gate

Used after refine (gate 1), design (gate 2), build (gate 3), review and QA (gate 4) and the deploy check (gate 5). `sf-adsd` is the plugin's CLI (see the deliver skill); `git.branch` in `sf-adsd.json` is the integration branch.

## Open the gate

1. `sf-adsd state stage-start gate<N>` (gate1 to gate5).
2. `sf-adsd state await gate`. This marks the person's next reply as a gate decision.
3. Send the gate message below, then stop and wait for the reply.

## The gate message

Keep it under 20 lines, in plain words:

```
**Approval <N> of 5: <what to approve>**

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
| 5 | the deploy check | the check-only deploy result, its org and test level ("not a clean-org check" when it ran on the run org); the run's totals (`sf-adsd status`); "ok" ends the run | the Jira epic, both pages |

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

- "ok", "yes", "approve" or the like: at gates 3 and 4, first "Merged pull requests" below. Then `sf-adsd state gate <N> approve`, `sf-adsd state stage-end gate<N> done`, and go to the next stage (after gate 5: `done`, in the deliver skill).
- Anything else that asks for a change: `sf-adsd state gate <N> changes`, then, with the person's words unchanged as the change request:
  - gate 1: `/sf-adsd:refine`; gate 2: `/sf-adsd:design`; gate 4: `/sf-adsd:qa`.
  - gate 3: the build stage again (`/sf-adsd:build` with the named story keys; it runs `sf-adsd state stage-start build`) on the stories' existing branches: its push updates their PRs.
  - gate 5: a fix round: `/sf-adsd:build` for the named problems on `fix/` branches, then gate 3, qa, gate 4, release and gate 5 again.

  The stage ends by opening its gate again: the new round is counted.
- A question about the work: answer it briefly, run `sf-adsd state await gate` again, and ask for ok or changes.

## Merged pull requests (gates 3 and 4)

Gate 3 checks the build PRs (`build` below), gate 4 the fix and docs PRs (`qa`).

1. `sf-adsd prs build` (or `qa`). One line per PR: `MERGED`, `OPEN` or `CLOSED`, the story, the URL, and `(conflict)` when GitHub shows one.
   - Exit 1: tell the person which PRs are still open and which show a conflict, run `sf-adsd state await gate`, and wait. No `sf-adsd state gate` call: this is not a new round.
   - Exit 3: tell the person GitHub could not read the PR on the `UNKNOWN` line (or the run log could not be read), run `sf-adsd state await gate`, and wait; again no `state gate` call and no new round.
2. **Dropped stories.** At gate 3, each `CLOSED` PR drops its story from the run. Before going on, name the stories stacked on it (its dependants in `.sf-adsd/design.md`) and ask, as a question (`sf-adsd state await question`), whether to rebuild them on the integration branch; otherwise they are dropped too. For each dropped story, `sf-adsd state event story_dropped '{"story":"<KEY>","gate":3}'`, move it to To Do in Jira (`getTransitionsForJiraIssue`, `transitionJiraIssue`) and add a comment that its PR was closed without merging (`addCommentToJiraIssue`). Stories to rebuild: after step 5, record `sf-adsd state gate 3 changes` instead of approving, and run them through the build stage again on the integration branch, as under "Record the reply". At gate 4, a `CLOSED` fix PR leaves its bug or finding open: say so in one line.
3. `git switch <git.branch> && git pull --ff-only`.
4. `sf-adsd pr-edits build` (or `qa`): it logs the developer's own commits on merged PRs as hand edits. If it says the commits are not in the local repo (exit 1), run the pull again, then `sf-adsd pr-edits` again.
5. **Sync the run org** with what was merged: the files from `git diff --name-only --diff-filter=AMR <build base>..HEAD -- force-app` (build base: `sf-adsd state get .stages.build.base_sha`), deployed with the `platform-metadata-deploy` skill to `orgAlias`. Record it: `sf-adsd state event deploy '{"purpose":"sync","outcome":"<Succeeded|Failed>","files":<n>}'`. If it failed, tell the person the top errors in plain words and ask (`sf-adsd state await question`) whether to fix them now, as a "changes" round with the errors as the change request, or go on.
