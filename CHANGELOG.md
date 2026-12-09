# Changelog

## 0.2.0 (2026-12-09)

Fixes from the first delivery run's retrospective.

- Access first: the architect puts the permission sets, and their assignment to the run's CLI user, in build step 1, so every story is checked with real records; the design template has a build order table and the design skill checks it before gate 2.
- Tests that were broken before the run: the architect runs the org's local tests during design; any agent can record `preexisting_test_failures`. The release test level (for example RunSpecifiedTests with the run's own test classes) is decided at gate 2, or gate 3 at the latest, stored with `sf-adsd state test-level`, used by the release and named in the pull request.
- Preflight checks that `origin` exists, is a GitHub repo and has `main`; setup tells the person before the run.
- Honest numbers: subagent hand-backs (and other harness messages) are no longer counted as human steering, and do not answer a pending gate or question; `!` shell commands are their own kind. Hand edits no longer count files a background subagent changed. Tests tell failures in the run's own classes from older ones. AC counts use the latest result per criterion.
- `sf-qa`, `sf-tech-writer` and `sf-config-dev` run on Sonnet; the others keep the session model.
- Build sends consecutive config-only stories on the same object to one `sf-config-dev` start, still one commit per story.
- A new request in a folder that holds a different, unfinished run asks to replace or resume; `sf-adsd state archive` moves the old run to `.sf-adsd/archive/<run id>/`.
- `sf-config-dev` has Salesforce notes from the run: Dynamic Related List filters, Flow entry criteria, trimmed standard-object overrides, auto-number starting numbers, required fields in permission sets, running `sf` outside the sandbox.
- QA counts come from the `ac_result` events (`sf-adsd ac`), never from the agent's text.
- New CLI commands: `sf-adsd ac`, `sf-adsd test-classes`, `sf-adsd state archive`, `sf-adsd state test-level`.

## 0.1.0 (2026-12-09)

First version.

- `/sf-adsd:deliver` runs refine, design, build, review and QA, and the deploy check, with three approval points; it resumes a stopped run.
- Eight agents: analyst, architect, configuration, Apex and LWC developers, reviewer, QA, technical writer.
- Jira and Confluence through Atlassian's remote MCP server.
- Run records: stage times, human messages by kind, approval rounds, questions, failed deploys, hand edits, acceptance-criteria results, defects, tests, deploy check, pull request, token use (`/sf-adsd:status`).
- `/sf-adsd:setup` and run-folder templates for the person preparing a run.
