# Changelog

## 0.6.0 (2026-12-17)

Editions: a run can do less than the whole cycle, and can run without Jira and Confluence or without GitHub. Three settings in `sf-adsd.json` choose it; their defaults keep the 0.5.0 process unchanged.

- `edition`:
  - `full` (default);
  - `build`: a new `intake` stage reads existing stories (Jira keys, or a Markdown file), then design, build, review and QA, with three approvals and no deploy check;
  - `plan`: refine and design, with two approvals and no code.
  - `sf-adsd stages` lists the edition's stages, and the deliver skill follows them. Gates keep their ids (`gate3` is always the build gate) and show their place: "Approval 2 of 3".
- `tracker: files`:
  - no Atlassian: `sf-adsd item` (epics, stories, bugs) and `sf-adsd page` keep the run's work in `.sf-adsd/tracker/`;
  - `skills/deliver/tracker-files.md` maps every Jira and Confluence step to them, and every agent reads it;
  - qa exports the items and pages on the docs branch to `docs/sf-adsd/<EPIC>/`;
  - setup skips the Atlassian sign-in and the Confluence space.
- `git.mode: local`:
  - story, fix and docs branches stay in the run folder;
  - `sf-adsd story-done` pushes nothing and logs `url` `local:<branch>`;
  - `sf-adsd prs` and `sf-adsd pr-edits` read those branches from git (MERGED once in the integration branch, CLOSED when deleted unmerged);
  - the person merges with `git merge --no-ff` at gates 3 and 4.
- Preflight checks only what the edition needs. It prints `edition: <e>, tracker <t>, git.mode <m>` and fails on an unknown value. It needs no Jira keys with the files tracker, no `gh` or `origin` with local git, and no writable `.git` in the plan edition (a warning there).
- New CLI commands: `sf-adsd edition`, `sf-adsd stages`, `sf-adsd item`, `sf-adsd page`.
- For a run: the run-folder template `settings.json` names this repo (`jaroslavsg/sf-adsd-plugin`) as the `sf-adsd` marketplace, and the preparer guide installs from it.
- For a run: the run-folder template `sf-adsd.json` has `edition`, `tracker` and `git.mode` with their defaults. A folder prepared earlier, without them, runs as the full edition with Jira and pull requests.

## 0.5.0 (2026-12-17)

Fixes from an independent test in a locked-down Docker sandbox on Windows. There, `.git` is read-only, `~/.sf` cannot be read and `.claude/settings.json` cannot be written. A run's process, gates and metrics are unchanged.

- Preflight checks that git can write in the run folder (`git writable`). A read-only `.git` (a folder shared from the host in direct mode) used to make `git switch -c` print success and change nothing. Preflight now fails and gives the way out: a clone on the sandbox's own disk as the run folder. Setup checks `git branch --show-current` after any switch.
- The org check reads `connectedStatus` from `sf org display --json` instead of trusting the exit code. `sf` can exit non-zero when it cannot write its own logs and still be connected. A status other than Connected is named in the failure.
- `.sf-adsd/` (the run's local state) is now in setup's exclude list and documented. Preflight fails when it is committed and warns when it is not ignored. The CLI no longer prints errors when it cannot add it to a read-only exclude file.
- `sf-adsd settings`: when the file cannot be written, it prints the command with the CLI's full path to run in a plain terminal (in a sandbox: a sandbox shell, where the plugin is installed). New `--print` shows the merged settings without writing them.
- Commands the person runs say where they run (Claude Code, Git Bash, Terminal or a sandbox shell). Windows steps no longer use bash syntax in cmd or PowerShell.
- New `docs/sandbox.md`:
  - the sandbox's GitHub token (`sbx secret set github ... --command "gh auth token"`, SSO authorization, `gh auth setup-git`);
  - installing over HTTPS;
  - the run folder as a clone on the sandbox's disk;
  - `core.autocrlf false`;
  - bringing an existing folder onto the integration branch from the host.
- For a run: preflight has two new lines (`git writable`, and the `.sf-adsd/` check under `run files`). Folders prepared with 0.4.0 get `.sf-adsd/` excluded by the session-start hook as before; rerun `/sf-adsd:setup` to add it explicitly.

## 0.4.0 (2026-12-16)

Lessons from the booking-upgrade delivery run on 0.3.0 (twelve stories, about 17.7M weighted tokens): fewer agent starts, fewer failed deploys, token metrics in the CLI, and Atlassian tools that match the plugin's own server.

- Fewer agent starts. Build sends a chain of stacked Apex stories to one `sf-apex-dev` start with a branch plan, as it already did for config-only stories, and resumes an agent that returned less than 4 minutes ago instead of starting a new one (a new start costs 60k tokens or more; after about 5 minutes the prompt cache has expired and a resume costs as much).
- Design sections instead of the whole page. The architect also writes the design as Markdown to `.sf-adsd/design-page.md`, with the build order's `design sections` naming its headings word for word; the developers read only their sections with the new `sf-adsd design-section`. The design skill checks the sections exist before gate 2.
- Build notes. The developer agents return a `learned` list (a failed deploy's cause and its fix); build appends it to `.sf-adsd/build-notes.md`, which every later agent reads first.
- Salesforce notes from the run's ten failed deploys: Flow XML (`triggerOrder`, `dynamicChoiceSets`, custom error messages), before-save Flows (no parent or formula fields), Path on an object without record types (`__MASTER__`), custom object files, FlexiPage details, long text fields in SOQL, user-mode test DML, exception class names, permission set licences. The architect designs emails outside the record save (a Queueable capped by the daily email allowance), plans the scheduling of scheduled jobs as a manual step, and blocks statuses that move back past insert-only checks.
- One command per finished story: `sf-adsd story-done <key> <branch> <base> <title>` (body on stdin) checks the commit and leftover files, pushes, opens or reuses the pull request and logs the `pr` event. Build, fix branches and the docs PR use it; it refuses `main`, `master`, the integration branch and branches outside `feature/`, `fix/` and `docs/`, and never force-pushes.
- Token metrics: `sf-adsd tokens` adds weighted totals (approximate, for ranking) by stage and by agent, agent start-up cost and the largest tool results, also in `tokens.json`; the run's last step shows them. Deliver suggests starting a run in a fresh session, since every step re-reads the conversation.
- Atlassian: agents and skills now name the tools of the plugin's own `atlassian` server (`getConfluenceContent`, `createConfluenceContent`, `updateConfluenceContent` with a snapshot token, `searchConfluence`, `addOrEditJiraIssueComment`, `transitionJiraIssue` with a target status), with `discover` and `executeRead`/`executeWrite` for the rest. They no longer reach for another, deprecated Atlassian connector. The tech writer updates a page only from a fresh read with its snapshot token (a trial write once replaced a design page's body); the run's parent page is renamed with a title-only update.
- Honest test results: a failure in the run's own test classes, or one caused by the run's automation, is a finding on the story that causes it, never a pre-existing failure.
- The session-start hook removes another installed sf-adsd version from PATH so plain `sf-adsd` runs this version, and preflight warns when another `sf-adsd` comes first on PATH.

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
