---
name: qa
description: Review and QA stage of the sf-adsd process. Has sf-reviewer review the branch, sends high findings back to the developers, has sf-qa check every acceptance criterion, sends bugs back once, has sf-tech-writer write the docs, then opens approval gate 3. Use from the deliver skill, or to redo QA with the person's changes.
argument-hint: "[change request]"
---

# Review and QA

`sf-adsd` is the CLI from `.sf-adsd/cli-path`; run from the run folder. Read `sf-adsd.json` for the config. The build stage's start commit is `sf-adsd state get .stages.build.base_sha`.

1. `sf-adsd state stage-start qa`.
2. **Review.** Dispatch `sf-reviewer` with the epic and story keys, the design page URL, `.sf-adsd/customizations.md`, the config and the build's start commit. Record its events. For each high finding, dispatch the developer agent for that story's layer (as in the build skill) with the finding, then record its events.
3. **QA.** Dispatch `sf-qa` with the epic and story keys, the design page URL and the config. Record its events (one `ac_result` per criterion, `defect` per bug, `tests`).
4. **Bugs, once.** If there are bugs, dispatch the developer agents for them (as in the build skill), then dispatch `sf-qa` again for those stories only and record its events. Bugs still open after this round go to gate 3 as open items.
5. **Docs.** Dispatch `sf-tech-writer` with the epic and story keys, the design page URL, the config, the build's start commit, the plugin root and the QA results. Record its events.
6. Save the findings, the AC results, the `needs_person` list and the open bugs to `.sf-adsd/qa.md`.
7. `sf-adsd state stage-end qa done`, then `sf-adsd hand-edits qa`.
8. Open gate 3 (`skills/deliver/gate.md` under the plugin root). List every `needs-person` criterion with its steps, so the person can check them in the org before replying.
