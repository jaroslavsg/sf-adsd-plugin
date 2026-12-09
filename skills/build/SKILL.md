---
name: build
description: Build stage of the sf-adsd process. Builds the approved stories in the design's build order, one at a time (consecutive config-only stories on one object together), sending each layer to sf-config-dev, sf-apex-dev or sf-lwc-dev, which deploy to the run org, test and commit. Use from the deliver skill, to resume a build, or to fix bugs and review findings.
argument-hint: "[story keys or bug keys to fix]"
---

# Build

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config.

1. `sf-adsd state stage-start build` (skip this when called from qa to fix findings; that work counts in qa).
2. Read the build order in `.sf-adsd/design.md` (one line per story: key, layers, main object, design sections). On a resume, skip stories whose commits are already on the branch (`git log --oneline`, commit messages start with the story key).
3. Group the stories into dispatches, in order:
   - Consecutive stories whose only layer is `config` and that have the same main object go to **one** `sf-config-dev` dispatch, in build order. Each agent start reads the design, the guideline and the org again (100k to 190k tokens), so this saves starts.
   - Every other story is dispatched alone, one layer at a time: one story at a time, because later stories may depend on earlier ones.
   - On a fix round (bugs or findings), dispatch one story at a time.
4. For each dispatch, for each layer in order, dispatch one agent and wait for it:
   - `config` → `sf-config-dev`
   - `apex` → `sf-apex-dev`
   - `lwc` → `sf-lwc-dev`

   Give it: the story key (or, for a grouped `sf-config-dev` dispatch, the story keys in order), the design page URL, the config, and on a fix the bug keys or findings. Each story still gets its own commit, with the story key at the start of the message: after a grouped dispatch, check `git log --oneline` for one commit per story.
5. After each agent: record its events; if it returned `needs-input`, follow "Questions to the person" in the deliver skill and dispatch it again (for a group, with the stories not yet committed); if `blocked`, stop and tell the person. If it recorded `check_blocked` because the run user lacked access, tell the person in one line: the design should have put access first, and the criterion is checked again in QA.
6. Tell the person one line per finished story (key, summary, done), nothing more.
7. `sf-adsd state stage-end build done`.
