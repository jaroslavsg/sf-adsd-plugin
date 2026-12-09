---
name: refine
description: Refinement stage of the sf-adsd process. Has the sf-analyst agent turn the business request into a Jira epic and stories with acceptance criteria, then opens approval gate 1. Use from the deliver skill, or to redo refinement with the person's changes.
argument-hint: "[change request]"
---

# Refine

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config.

1. `sf-adsd state stage-start refine`.
2. Dispatch the `sf-analyst` agent with: the request from `.sf-adsd/request.md` word for word; the config (org alias, Jira site and project key, Confluence space key, branch); the plugin root; on a re-run, the change request and the epic key from `.sf-adsd/stories.md`.
3. If the result is `needs-input`, follow "Questions to the person" in the deliver skill, then dispatch `sf-analyst` again with the answers.
4. Save the epic key and story keys to `.sf-adsd/stories.md`, and the `customizations` block to `.sf-adsd/customizations.md`. Record the result's events (`sf-adsd state events`, as in the deliver skill).
5. `sf-adsd state stage-end refine done`.
6. Open gate 1 (read `skills/deliver/gate.md` in the folder `sf-adsd root` prints).
