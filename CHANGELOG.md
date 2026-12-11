# Changelog

## 0.3.0 (2026-12-11)

A delivery with story branches and pull requests, five approval gates and rendered diagrams. There is no switch back to the 0.2.0 process.

- Five approval gates: refine, design, build (story pull requests), QA, deploy check. The run adds `gate3`, `gate4` and `gate5` to its stages.
- A branch and a pull request per story into the integration branch (`git.branch`, for example `develop`). You merge them at gate 3 with a merge commit; closing a pull request drops its story. The run never opens a pull request into `main`, never pushes the integration branch and never touches `main`: people promote the integration branch themselves. QA fixes and docs go on `fix/` and `docs/` branches with their own pull requests, merged at gate 4.
- Two technical stories: "Data model and access" (built first) and "Pages and layouts" (built last; it also holds the access to what user stories create). The design has a build order with components and depends-on, and a branch plan at gate 2.
- Refine reads the Jira history (done and open work) and the Confluence space's pages. The Confluence space is asked at the start of each run, with one parent page per run (no more space key in setup).
- Diagrams are rendered by Kroki (`diagrams.renderer` in `sf-adsd.json`, default `https://kroki.io`); the source stays in a collapsible section. `perl` and `curl` are now needed (macOS has both).
- After gates 3 and 4 the run pulls and does a sync deploy of the merged changes to the run org.
- Run-folder permissions changed, which matters when runs are compared: new allow rules for `feature/`, `fix/` and `docs/` branches, `git pull --ff-only`, `git fetch` and `gh pr list`; new deny rules for force pushes. A push naming `main`, `master` or the integration branch, a refspec push included, is caught by the branch-name deny rules. The old `run/*` rules stay for folders prepared with 0.2.0.
- Run files (`sf-adsd.json`, `.mcp.json`, an untracked `.claude/settings.json`) go in `.git/info/exclude` and are not committed. Preflight checks this, and that the integration branch exists locally and is not ahead of `origin/<branch>`.
- Upgrading a folder prepared with 0.2.0: it has `sf-adsd.json` and `.mcp.json` committed, which preflight now fails. Run setup again, or `git rm --cached sf-adsd.json .mcp.json`, commit, and add them to `.git/info/exclude`. A `confluence` key left in `sf-adsd.json` is ignored.
- Known limitation: hand edits a developer pushes to an open pull request before a gate 3 "changes" rebuild of that story, or to a merged pull request whose story is rebuilt on `-2`, are not counted.
- New CLI commands: `sf-adsd prs`, `sf-adsd pr-edits`, `sf-adsd diagram`, `sf-adsd state confluence`; `sf-adsd status` shows gate rounds 1 to 5, pull requests opened, dropped stories, sync deploys and the Jira history.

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
