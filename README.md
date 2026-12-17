# sf-adsd

A Claude Code plugin for AI-driven Salesforce delivery. You give Claude a business request; it takes the request through a full delivery process and asks you to approve the result at five points:

```
Request → Refine → ✋1 → Design → ✋2 → Build → ✋3 → Review & QA → ✋4 → Deploy check → ✋5
```

- **Refine:** studies the org, the repo docs and the Jira history, then writes an epic and stories with acceptance criteria in Jira.
- **Design:** writes the technical design in Confluence, with a reason for every choice between configuration and code, diagrams, technical stories and a branch plan.
- **Build:** builds story by story (configuration, Apex, Lightning Web Components), deploys to the run's org and tests. Each story gets its own branch and a pull request into the integration branch (for example `develop`). You review and merge the pull requests at approval point 3.
- **Review & QA:** Code Analyzer and a guideline review, a check of every acceptance criterion, and a "how it works" page in Confluence for the people who use the solution. Fixes and docs go on their own branches with pull requests, merged at approval point 4.
- **Deploy check:** a check-only deploy with all local tests to a clean org, then approval point 5.

The run never merges a pull request, never pushes the integration branch and never touches `main`: you promote the integration branch yourself. While a run is going, the integration branch is the run's alone: nobody else should push to it.

The plugin also records the run's numbers: time per stage, your messages by kind, approval rounds, failed deploys, hand edits, test results and Claude's own token use.

## Editions

Not every team wants the whole cycle, Jira access or GitHub. Three settings in the run folder's `sf-adsd.json` choose what a run does (`/sf-adsd:setup` asks for them):

| Setting | Values |
| --- | --- |
| `edition` | `full` (default): the whole process above, five approvals. `build`: starts from stories you already have (Jira keys, or a Markdown file), then design, build, and review & QA; three approvals, no deploy check (run `/sf-adsd:release` on its own if you want one). `plan`: stories and a technical design only; two approvals, no code |
| `tracker` | `jira` (default): Jira and Confluence. `files`: no Atlassian access; stories, bugs and pages are kept as files in the run folder and reach the repo as Markdown in `docs/sf-adsd/<epic key>/` with the docs pull request |
| `git.mode` | `pr` (default): branches pushed to GitHub with pull requests. `local`: story branches stay in the run folder and you merge them yourself; no GitHub needed |

The run's numbers are recorded the same way in every edition. Gates keep their ids (`gate3` is always the build gate), so runs stay comparable.

## Running a delivery

Someone has prepared the run folder for you (see [docs/run-preparer.md](docs/run-preparer.md)). Then:

1. Open the run folder in Claude Code (the desktop app's Code tab, or `claude` in a terminal) and trust the folder when asked.
2. When Claude Code offers to install the plugins the folder's settings name, accept. If it does not offer, run these in a terminal in the run folder, then restart Claude Code there:

   ```bash
   claude plugin marketplace add jaroslavsg/sf-adsd-plugin
   claude plugin install sf-adsd@sf-adsd --scope project
   ```

   Project scope keeps the plugin to this folder: it does nothing in your other projects.
3. Sign in to Atlassian: type `/mcp`, choose `atlassian`, sign in in the browser, and pick your site.
4. Make sure the Salesforce CLI is logged in to the run's org (`sf org list`); if not, `sf org login web --alias <alias>`.
5. Type `/sf-adsd:deliver` followed by your business request.

At each approval point Claude tells you what to check and gives you links. Reply **ok** to continue, or say what to change. If Claude asks a question, answer it in a line. Type `/sf-adsd:status` at any time to see where the run is and its numbers.

Start each run in a fresh Claude Code session: every step re-reads the conversation, so earlier work in the same session makes the whole run costlier. A run of ten or so stories uses most of a 5-hour usage window; if Claude stops on a usage limit, type `/sf-adsd:deliver` after the reset to continue. If Claude Code restarts, type `/sf-adsd:deliver` to continue where the run stopped.

## Commands

| Command | What it does |
| --- | --- |
| `/sf-adsd:deliver <request>` | Runs the whole process, or continues a run |
| `/sf-adsd:refine`, `/sf-adsd:design`, `/sf-adsd:build`, `/sf-adsd:qa`, `/sf-adsd:release` | Runs one stage again |
| `/sf-adsd:status` | Shows where the run is and its numbers |
| `/sf-adsd:setup` | Prepares a run folder (for the person preparing a run) |

## What it needs

Claude Code 2.1.275 or later, the Salesforce CLI (`sf`), `git`, `jq`, `perl` and `curl` (macOS has both), the GitHub CLI (`gh`), and an Atlassian Cloud site with Jira and Confluence. It works with Salesforce's own plugins (`salesforce-development`, `salesforce-code-quality`, `experience-lwc` from `forcedotcom/sf-skills`), which the run folder's settings turn on.

Running Claude Code in a Docker sandbox? See [docs/sandbox.md](docs/sandbox.md): the run folder must be a clone with a writable `.git`, and GitHub needs a token in the sandbox.

## Diagrams

Design diagrams are rendered to images by a Kroki service. The diagram source is sent to that service (`https://kroki.io` by default). For client work, self-host Kroki and set `diagrams.renderer` in `sf-adsd.json`. The source also stays in a collapsible section on the Confluence page.

## Token use

`sf-adsd tokens` (run in the run folder) shows Claude's token use for the run: totals per model, and weighted totals by stage, by agent, agent start-up and the largest tool results. The run ends with this report.

## Developing the plugin

Scripts are bash 3.2 and jq, in `scripts/`. Run the tests with `tests/run-tests.sh` and check the plugin with `claude plugin validate . --strict`.

License: MIT.
