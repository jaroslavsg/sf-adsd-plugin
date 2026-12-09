---
name: qa
description: Review and QA stage of the sf-adsd process. Has sf-reviewer review the branch, sends high findings back to the developers, has sf-qa check every acceptance criterion, sends bugs back once, has sf-tech-writer write the docs, then opens approval gate 3. Use from the deliver skill, or to redo QA with the person's changes.
argument-hint: "[change request]"
---

# Review and QA

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config. The build stage's start commit is `sf-adsd state get .stages.build.base_sha`.

1. `sf-adsd state stage-start qa`. If a change request was given (the person's words at gate 3), first find the stories and layers it touches and dispatch the developer agent for each (as in the build skill) with the change request word for word; record their events. Review and QA below then cover the change.
2. **Review.** Dispatch `sf-reviewer` with the epic and story keys, the design page URL, `.sf-adsd/customizations.md`, the config and the build's start commit. Record its events. For each high finding, dispatch the developer agent for that story's layer (as in the build skill) with the finding, then record its events.
3. **QA.** Dispatch `sf-qa` with the epic and story keys, the design page URL, the config and the run's own test classes (`sf-adsd test-classes`). Record its events (one `ac_result` per criterion, `defect` per bug, `tests`).
4. **Bugs, once.** If there are bugs, dispatch the developer agents for them (as in the build skill), then dispatch `sf-qa` again for those stories only and record its events. Bugs still open after this round go to gate 3 as open items.
5. **Docs.** Dispatch `sf-tech-writer` with the epic and story keys, the design page URL, the config, the build's start commit, the plugin root and the QA results. Record its events.
6. **Count from the events.** Run `sf-adsd ac`: it counts the recorded `ac_result` events, the latest result per criterion. Use its numbers in `.sf-adsd/qa.md` and at gate 3, never the counts in an agent's text. If the agent's text says otherwise, say in one line that its summary was off and the events were used. If a criterion has no `ac_result` event, ask `sf-qa` for it before the gate.
7. Save the findings, the AC results (with the counts from step 6), the `needs_person` list and the open bugs to `.sf-adsd/qa.md`.
8. `sf-adsd state stage-end qa done`.
9. Open gate 3 (read `skills/deliver/gate.md` in the folder `sf-adsd root` prints). List every `needs-person` criterion with its steps, so the person can check them in the org before replying. If the review or QA found tests from before the run that fail (a `preexisting_test_failures` event, or a `tests` event with `failed_existing`) and no release test level is recorded yet, gate 3 carries that decision ("Release test level" in `gate.md`): the release then uses the agreed level instead of failing. In the test results, say which failures are in the run's own classes and which in older ones.
