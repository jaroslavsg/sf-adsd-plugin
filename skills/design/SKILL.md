---
name: design
description: Design stage of the sf-adsd process. Has the sf-architect agent write the technical design page in Confluence for the approved stories, with the technical stories and a build order with dependencies, then writes the branch plan and opens approval gate 2. Use from the deliver skill, or to redo the design with the person's changes.
argument-hint: "[change request]"
---

# Design

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config.

**`tracker files`** (`sf-adsd edition`): every Jira and Confluence step follows `skills/deliver/tracker-files.md` (in the folder `sf-adsd root` prints), and its path goes to the agent. There is no Confluence space or parent page: skip the steps that read, check or rename them.

1. `sf-adsd state stage-start design`.
2. Dispatch the `sf-architect` agent with: the epic and story keys from `.sf-adsd/stories.md`; the list in `.sf-adsd/customizations.md`; the config (including `deployCheckOrgAlias` and `git.branch`); the run's Confluence space and parent page id (`sf-adsd state get .confluence.space`, `sf-adsd state get .confluence.parent_page_id`; if the id is empty, tell the architect there is no parent page, so the page goes to the space root); the plugin root; on a re-run, the change request, the page URL and the technical story keys from `.sf-adsd/design.md`, so the architect updates its technical stories instead of creating new ones.
3. If the result is `needs-input`, follow "Questions to the person" in the deliver skill, then dispatch `sf-architect` again with the answers.
4. Save to `.sf-adsd/design.md`: the design page URL, the `technical_stories` line, the `build_order` block as returned (its header row `key | layers | main object | components | depends on | design sections` included), the `diagrams` line and the `release_tests` line. Record the result's events (`sf-adsd state events`, as in the deliver skill).
5. Check the build order before the gate. Dispatch `sf-architect` again with the problems as a change request when:
   - two stories list the same file in `components` and neither depends on the other, directly or through other stories in `depends on` (their branches would both change the file, and the second PR would conflict);
   - a `depends on` names a story that is not earlier in the build order, or a key that is not in the run;
   - the data model and access story is not first, or the pages and layouts story is not last (when the run has them).
   - `sf-adsd design-section` finds no `.sf-adsd/design-page.md`, or a row's `design sections` names a heading it cannot find (`sf-adsd design-section "<heading>"` exits 1): the developers read their sections from that file.
6. Write the branch plan under `## Branch plan` in `.sf-adsd/design.md`, from the build order. Every branch is `feature/<KEY>`. A story with no `depends on` starts from the integration branch (`git.branch`); a story with one starts from that story's branch; a story with several (usually the pages story) starts from a local merge of their branches. For example:

   ```
   <git.branch>
    └─ feature/KEY-10  Technical: data model and access
        ├─ feature/KEY-2  <summary>
        ├─ feature/KEY-3  <summary>
        └─ feature/KEY-4  <summary>
   feature/KEY-11  Technical: pages and layouts   (from a local merge of KEY-2, KEY-3, KEY-4)
   ```

7. `sf-adsd state stage-end design done`.
8. Open gate 2 (read `skills/deliver/gate.md` in the folder `sf-adsd root` prints). Show the branch plan from `.sf-adsd/design.md` in the gate message as a code block, and the technical story keys. If the `diagrams` line names diagrams left as source only, or the page went to the space root, say so under Open. If the design proposes a release test level other than RunLocalTests, put it in the gate message as a decision ("Release test level" in `gate.md`).
