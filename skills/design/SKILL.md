---
name: design
description: Design stage of the sf-adsd process. Has the sf-architect agent write the technical design page in Confluence for the approved stories, then opens approval gate 2. Use from the deliver skill, or to redo the design with the person's changes.
argument-hint: "[change request]"
---

# Design

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config.

1. `sf-adsd state stage-start design`.
2. Dispatch the `sf-architect` agent with: the epic and story keys from `.sf-adsd/stories.md`; the list in `.sf-adsd/customizations.md`; the config; the plugin root; on a re-run, the change request and the page URL from `.sf-adsd/design.md`.
3. If the result is `needs-input`, follow "Questions to the person" in the deliver skill, then dispatch `sf-architect` again with the answers.
4. Save the design page URL and the `build_order` block to `.sf-adsd/design.md`. Record the result's events (`sf-adsd state events`, as in the deliver skill).
5. `sf-adsd state stage-end design done`.
6. Open gate 2 (read `skills/deliver/gate.md` in the folder `sf-adsd root` prints).
