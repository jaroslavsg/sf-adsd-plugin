---
name: build
description: Build stage of the sf-adsd process. Builds the approved stories one at a time in the design's build order, sending each layer to sf-config-dev, sf-apex-dev or sf-lwc-dev, which deploy to the run org, test and commit. Use from the deliver skill, to resume a build, or to fix bugs and review findings.
argument-hint: "[story keys or bug keys to fix]"
---

# Build

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config.

1. `sf-adsd state stage-start build` (skip this when called from qa to fix findings; that work counts in qa).
2. Read the build order in `.sf-adsd/design.md`. On a resume, skip stories whose commits are already on the branch (`git log --oneline`, commit messages start with the story key).
3. For each story in order, for each of its layers in order, dispatch one agent and wait for it:
   - `config` → `sf-config-dev`
   - `apex` → `sf-apex-dev`
   - `lwc` → `sf-lwc-dev`

   Give it: the story key, the design page URL, the config, and on a fix the bug keys or findings. One story at a time: later stories may depend on earlier ones.
4. After each agent: record its events; if it returned `needs-input`, follow "Questions to the person" in the deliver skill and dispatch it again; if `blocked`, stop and tell the person.
5. Tell the person one line per finished story (key, summary, done), nothing more.
6. `sf-adsd state stage-end build done`.
