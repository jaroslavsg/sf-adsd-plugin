---
name: refine
description: Refinement stage of the sf-adsd process. Has the sf-analyst agent turn the business request into a Jira epic and stories with acceptance criteria, then opens approval gate 1. Use from the deliver skill, or to redo refinement with the person's changes.
argument-hint: "[change request]"
---

# Refine

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config.

**`tracker files`** (`sf-adsd edition`): every Jira and Confluence step follows `skills/deliver/tracker-files.md` (in the folder `sf-adsd root` prints), and its path goes to the agent. There is no Confluence space or parent page: skip the steps that read, check or rename them.

1. `sf-adsd state stage-start refine`.
2. Dispatch the `sf-analyst` agent with: the request from `.sf-adsd/request.md` word for word; the config (org alias, Jira site and project key, branch); the run's Confluence space and parent page id (`sf-adsd state get .confluence.space`, `sf-adsd state get .confluence.parent_page_id`; if the id is empty, tell the analyst there is no parent page); the plugin root; on a re-run, the change request and the epic key from `.sf-adsd/stories.md`.
3. If the result is `needs-input`, follow "Questions to the person" in the deliver skill, then dispatch `sf-analyst` again with the answers.
4. Save the epic key and story keys to `.sf-adsd/stories.md`, and the `customizations` block to `.sf-adsd/customizations.md`. Record the result's events (`sf-adsd state events`, as in the deliver skill); they include the analyst's `jira_history` event, which gate 1 shows. Then rename the run's parent Confluence page after the epic. If `sf-adsd state get .confluence.parent_page_id` prints nothing, skip the rename and say at gate 1 that the run has no parent page. Otherwise read the page with `getConfluenceContent` (`detail: "full"`) for its `snapshotToken`, then call `updateConfluenceContent` with only the new `title` `<EPIC-KEY>: <epic summary>` and that `snapshotToken`: send no body, so the page's content stays as it is. If the rename fails, say so at gate 1 and go on.
5. `sf-adsd state stage-end refine done`.
6. Open gate 1 (read `skills/deliver/gate.md` in the folder `sf-adsd root` prints).
