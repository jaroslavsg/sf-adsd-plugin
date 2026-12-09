# sf-adsd

A Claude Code plugin for AI-driven Salesforce delivery. You give Claude a business request; it takes the request through a full delivery process and asks you to approve the result at three points:

```
Request → Refine → ✋ 1 → Design → ✋ 2 → Build → Review & QA → ✋ 3 → Deploy check + pull request
```

- **Refine:** studies the org, the repo docs and the Jira history, then writes an epic and stories with acceptance criteria in Jira.
- **Design:** writes the technical design in Confluence, with a reason for every choice between configuration and code.
- **Build:** builds story by story (configuration, Apex, Lightning Web Components), deploys to the run's org, tests and commits.
- **Review & QA:** Code Analyzer and a guideline review, a check of every acceptance criterion, and a "how it works" page in Confluence for the people who use the solution.
- **Deploy check:** a check-only deploy with all local tests to a clean org, then a pull request.

The plugin also records the run's numbers: time per stage, your messages by kind, approval rounds, failed deploys, hand edits, test results and Claude's own token use.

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

At each approval point Claude tells you what to check and gives you links. Reply **ok** to continue, or say what to change. If Claude asks a question, answer it in a line. Type `/sf-adsd:status` at any time to see where the run is and its numbers. If Claude Code restarts, type `/sf-adsd:deliver` to continue where the run stopped.

## Commands

| Command | What it does |
| --- | --- |
| `/sf-adsd:deliver <request>` | Runs the whole process, or continues a run |
| `/sf-adsd:refine`, `/sf-adsd:design`, `/sf-adsd:build`, `/sf-adsd:qa`, `/sf-adsd:release` | Runs one stage again |
| `/sf-adsd:status` | Shows where the run is and its numbers |
| `/sf-adsd:setup` | Prepares a run folder (for the person preparing a run) |

## What it needs

Claude Code 2.1.275 or later, the Salesforce CLI (`sf`), `git`, `jq`, the GitHub CLI (`gh`), and an Atlassian Cloud site with Jira and Confluence. It works with Salesforce's own plugins (`salesforce-development`, `salesforce-code-quality`, `experience-lwc` from `forcedotcom/sf-skills`), which the run folder's settings turn on.

## Developing the plugin

Scripts are bash 3.2 and jq, in `scripts/`. Run the tests with `tests/run-tests.sh` and check the plugin with `claude plugin validate . --strict`.

License: MIT.
