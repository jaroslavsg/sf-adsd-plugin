# Preparing a run

For the person who sets up a delivery run before someone else runs it.

## What must exist first

The plugin creates none of these; each run has its own.

| Item | Notes |
| --- | --- |
| The run's Salesforce org | Logged in with the Salesforce CLI under an alias (`sf org login web --alias <alias>`) |
| A deploy-check org | A fresh org with the same starting configuration, used only for the final check-only deploy. Optional: without it the check runs on the run's org and is reported as "not a clean-org check" |
| A Jira project | Its key; the project's workflow should have To Do, In Progress, a review status and Done |
| A Confluence space | Its key |
| An Atlassian user for the run | With access to this Jira project and Confluence space only: Claude sees everything the signed-in user sees |
| The project repo | Cloned, on the run's own branch (never `main`), with `docs/guideline.md` and `docs/project-notes.md` if the project has them. Its `origin` is the GitHub repo, which already has `main` (an empty repo cannot take the pull request) |
| GitHub CLI | Logged in (`gh auth login`), to open the pull request at the end |

## Set up the run folder

1. Open the cloned repo, on the run branch, in Claude Code.
2. Install the plugin for this folder only, in a terminal in the folder, then restart Claude Code:

   ```bash
   claude plugin marketplace add jaroslavsg/sf-adsd-plugin
   claude plugin install sf-adsd@sf-adsd --scope project
   ```
3. Type `/sf-adsd:setup`. Claude asks for the org aliases, the Jira site and project key, the Confluence space key and the branch, writes `sf-adsd.json` and `.claude/settings.json` (Salesforce CLI commands run without asking only on the run's two org aliases), runs the readiness check, and commits both files on the run branch after you confirm.
4. Restart Claude Code in the folder, type `/mcp`, choose `atlassian` and sign in as the run's Atlassian user.

Hand the folder over. The person running the delivery starts with `/sf-adsd:deliver <business request>`.

## After the run

The run's records are in `.sf-adsd/` in the run folder (not committed): `state.json`, `log/run.jsonl` (stages, gates, questions, results), `log/prompts.jsonl` (every human message with its kind), `log/edits.jsonl` (files Claude wrote) and `log/tokens.json`. `/sf-adsd:status` summarises them. Copy the folder before deleting the clone. A new request in the same folder archives the old run's records to `.sf-adsd/archive/<run id>/` (`sf-adsd state archive`); for an unfinished run, Claude asks first.
