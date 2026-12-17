# Preparing a run

For the person who sets up a delivery run before someone else runs it.

## What must exist first

The machine needs `jq`, `git`, `sf`, `gh`, `perl` and `curl` (macOS has `perl` and `curl`). Preflight does not check `perl` and `curl`: a missing one shows up when the run renders a diagram.

Running Claude Code in a Docker sandbox (a read-only `.git`, no GitHub login, blocked settings file)? Read [sandbox.md](sandbox.md) first: the run folder must be a clone on the sandbox's own disk.

The plugin creates none of these; each run has its own.

| Item | Notes |
| --- | --- |
| The run's Salesforce org | Logged in with the Salesforce CLI under an alias (`sf org login web --alias <alias>`) |
| A deploy-check org | A fresh org with the same starting configuration, used only for the final check-only deploy. Optional: without it the check runs on the run's org and is reported as "not a clean-org check" |
| A Jira project | Its key; the project's workflow should have To Do, In Progress, a review status and Done |
| An Atlassian user for the run | With access to this Jira project and the Confluence space only: Claude sees everything the signed-in user sees |
| The project repo | Cloned, on the integration branch (for example `develop`, never `main`), which exists on `origin`, is fetched, and is not ahead of `origin/<branch>` (if it is behind, `git pull --ff-only`); with `docs/guideline.md` and `docs/project-notes.md` if the project has them. Its `origin` is the GitHub repo and must have the integration branch (the story pull requests go into it) |
| GitHub CLI | Logged in (`gh auth login`), to open and read the story pull requests |

## Choose the edition

`/sf-adsd:setup` asks for the edition (`full`, `build` or `plan`), the tracker (`jira` or `files`) and the git mode (`pr` or `local`); the [README](../README.md#editions) says what each does. What must exist depends on them:

- With `tracker files`, skip the Jira project and the Atlassian user in the table above.
- With `git.mode local`, skip GitHub: the repo needs no `origin`, and `gh` is not needed.
- In the plan edition, skip GitHub and the deploy-check org: the run writes no code.

## Set up the run folder

1. Open the cloned repo, on the integration branch, in Claude Code.
2. Install the plugin for this folder only, in a terminal in the folder, then restart Claude Code:

   ```bash
   claude plugin marketplace add ideaport-riga/ai-driven-sf-delivery
   claude plugin install sf-adsd@sf-adsd --scope project
   ```
3. Type `/sf-adsd:setup`. Each command it gives you to run yourself says where to run it (Claude Code, Git Bash, Terminal or a sandbox shell). Claude asks for the org aliases, the Jira site and project key and the integration branch, writes `sf-adsd.json` and `.claude/settings.json` (Salesforce CLI commands run without asking only on the run's two org aliases), keeps the run files out of git (`.git/info/exclude`) and runs the readiness check. Nothing is committed. The Confluence space is not asked here: the run asks for it at its start. `sf-adsd.json` also holds `diagrams.renderer` (default `https://kroki.io`; point it at a self-hosted Kroki for client work).
4. Restart Claude Code in the folder, type `/mcp`, choose `atlassian` and sign in as the run's Atlassian user.

Hand the folder over. `sf-adsd.json`, `.mcp.json`, `.sf-adsd/` (the run's local state) and an untracked `.claude/settings.json` are excluded from git, never committed. The person running the delivery starts with `/sf-adsd:deliver <business request>`.

## Folders prepared with 0.2.0

Such a folder has `sf-adsd.json` and `.mcp.json` committed, which preflight now fails. Run `/sf-adsd:setup` again, or run `git rm --cached sf-adsd.json .mcp.json`, commit, and add both files to `.git/info/exclude`. A `confluence` key left in `sf-adsd.json` is ignored: the run asks for the space at its start.

## After the run

The run's records are in `.sf-adsd/` in the run folder (not committed): `state.json`, `log/run.jsonl` (stages, gates, questions, results), `log/prompts.jsonl` (every human message with its kind), `log/edits.jsonl` (files Claude wrote) and `log/tokens.json`. `/sf-adsd:status` summarises them. Copy the folder before deleting the clone. A new request in the same folder archives the old run's records to `.sf-adsd/archive/<run id>/` (`sf-adsd state archive`); for an unfinished run, Claude asks first.
