# Approval gate

Used after refine (gate 1), design (gate 2) and qa (gate 3). `sf-adsd` is the plugin's CLI (see the deliver skill).

## Open the gate

1. `sf-adsd state stage-start gate<N>` (gate1, gate2 or gate3).
2. `sf-adsd state await gate`. This marks the person's next reply as a gate decision.
3. Send the gate message below, then stop and wait for the reply.

## The gate message

Keep it under 20 lines, in plain words:

```
**Approval <N> of 3: <what to approve>**

Done: <3 to 5 short lines on what was produced>

Please check:
- <2 to 5 things to look at, each one thing a person can judge>

Links: <links as below>
Open: <open questions or items that need a person, or "nothing">

Reply **ok** to continue, or say what to change.
```

| Gate | What to approve | Please check | Links |
| --- | --- | --- | --- |
| 1 | the stories in Jira | each story is something the business asked for; nothing asked for is missing; each acceptance criterion can be checked; the existing configuration the work touches | Jira: `https://<jira.site>/issues/?jql=project%3D<KEY>%20AND%20issuetype%3DStory` and the epic |
| 2 | the technical design | each configuration-or-code choice has a reason that makes sense; nothing existing breaks; the test plan covers every story; the permission sets come in build step 1, so every story is checked with real records | the design page |
| 3 | the result | the QA results; each criterion marked "needs a person", with the steps to check it in the org; the "how it works" page; approving also pushes the branch and opens the pull request | Jira epic, both pages, `git diff --stat` since the build started |

## Release test level

At gate 2 or gate 3, when a `preexisting_test_failures` event was recorded (`jq -c 'select(.type == "preexisting_test_failures")' .sf-adsd/log/run.jsonl`) and `sf-adsd state get .release_tests.level` prints nothing, add this decision to the gate message, above "Reply ok":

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

- "ok", "yes", "approve" or the like: `sf-adsd state gate <N> approve`, then `sf-adsd state stage-end gate<N> done`, and go to the next stage.
- Anything else that asks for a change: `sf-adsd state gate <N> changes`, then run the stage before the gate again (`/sf-adsd:refine`, `/sf-adsd:design` or `/sf-adsd:qa`) with the person's words, unchanged, as its change request. Then open the gate again: the new round is counted.
- A question about the work: answer it briefly, run `sf-adsd state await gate` again, and ask for ok or changes.
