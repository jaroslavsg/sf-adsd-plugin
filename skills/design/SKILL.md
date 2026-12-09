---
name: design
description: Design stage of the sf-adsd process. Has the sf-architect agent write the technical design page in Confluence for the approved stories, then opens approval gate 2. Use from the deliver skill, or to redo the design with the person's changes.
argument-hint: "[change request]"
---

# Design

`sf-adsd` is the CLI from `.sf-adsd/cli-path`; run from the run folder. Read `sf-adsd.json` for the config.

1. `sf-adsd state stage-start design`.
2. Dispatch the `sf-architect` agent with: the epic and story keys from `.sf-adsd/stories.md`; the list in `.sf-adsd/customizations.md`; the config; the plugin root; on a re-run, the change request and the page URL from `.sf-adsd/design.md`.
3. If the result is `needs-input`, follow "Questions to the person" in the deliver skill, then dispatch `sf-architect` again with the answers.
4. Save the design page URL and the `build_order` block to `.sf-adsd/design.md`. Record the result's events.
5. `sf-adsd state stage-end design done`, then `sf-adsd hand-edits design`.
6. Open gate 2 (`skills/deliver/gate.md` under the plugin root).
