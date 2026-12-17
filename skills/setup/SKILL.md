---
name: setup
description: Prepare a run folder for the sf-adsd delivery process. Writes sf-adsd.json and .claude/settings.json into a clone of the project repo on its integration branch, keeps the run files out of git, and checks readiness. Commits nothing. For the person who prepares a run, not for the run itself.
disable-model-invocation: true
argument-hint: "[integration branch]"
---

# Prepare a run folder

You are helping the person who prepares a delivery run. The current folder must be a clone of the project's Salesforce repo (it has `sfdx-project.json`). Use plain words: this person may not know Claude Code.

**Commands the person runs themselves.** Say where each block runs, above it: "in this folder in Claude Code", "in a sandbox shell", "in Git Bash on Windows" or "in Terminal on macOS". Give bash syntax only for bash (Git Bash, Terminal, a sandbox shell); for PowerShell or cmd give a version written for it, or say to use Git Bash. One command per line, no `$( )`, `&&` or `||`, so it works when pasted anywhere. For a person on Windows in a sandbox, see `<plugin>/docs/sandbox.md`.

## 1. Find the plugin's files

The plugin root is `${CLAUDE_PLUGIN_ROOT}`. If that text is not a real path, find it with:

```bash
ls -d ~/.claude/plugins/cache/sf-adsd/sf-adsd/*/ | sort -V | tail -1
```

Call it `<plugin>`. The templates are in `<plugin>/templates/run-folder/`, and the CLI is `<plugin>/scripts/sf-adsd`.

## 2. Check the folder

- `sfdx-project.json` exists. Otherwise stop and say this is not a Salesforce project folder.
- Git can write here: `"<plugin>/scripts/sf-adsd" preflight` reports `git writable`. Some sandboxes share the project folder with a read-only `.git`: git then prints success and changes nothing. If it is read-only, stop and give the person the way out from that check's message: clone the repo to a writable disk inside the sandbox (`git clone <origin url> ~/work/<repo>`, in a sandbox shell; GitHub needs a login there, see `<plugin>/docs/sandbox.md`), open that folder in Claude Code and run `/sf-adsd:setup` there. Do not try git writes in a read-only folder.
- The current branch is the integration branch (the argument, if given), for example `develop`: the branch every story's pull request goes into. It must not be `main` or `master`. If the branch does not exist yet, ask before creating it with `git switch -c <branch>`. After any switch, check `git branch --show-current`: if it does not print the new branch, the switch did not happen (a read-only `.git`, above); say so instead of going on.
- Tell the person to run `git fetch` and to be on the integration branch with the same commits as `origin/<branch>` (`git pull --ff-only` if it is behind). Preflight checks this.
- If `sf-adsd.json` already exists, show it and ask whether to change it or keep it.

## 3. Ask for the run's values

Ask one short question at a time, and show what you will write before writing it. Start with the edition, the tracker and the git mode: they decide which of the other values are needed.

| Value | What it is |
| --- | --- |
| `edition` | `full` (default): the whole process, from the business request to a deploy check, five approvals. `build`: starts from stories that already exist (Jira keys, or a Markdown file), then design, build and review & QA, three approvals, no deploy check. `plan`: stories and a technical design only, two approvals, no code and no git branches |
| `tracker` | `jira` (default): stories in Jira and pages in Confluence. `files`: no Atlassian access needed; the run keeps its stories, bugs and pages as files in `.sf-adsd/tracker/`, and the docs pull request copies them to `docs/sf-adsd/<epic key>/` in the repo |
| `git.mode` | `pr` (default): each story on a branch pushed to GitHub with a pull request. `local`: the branches stay in this folder, nothing is pushed, no GitHub needed; the person merges them into the integration branch. Not asked in the plan edition |
| `orgAlias` | The Salesforce CLI alias of the org this run builds in (`sf org list` shows them) |
| `deployCheckOrgAlias` | The alias of a fresh org on the same baseline, used only for the final check-only deploy. It may be empty: the check then runs on the run org and is labelled "not a clean-org check" |
| `jira.site` | The Atlassian site, such as `yourcompany.atlassian.net`. Only with the Jira tracker |
| `jira.projectKey` | The key of this run's own Jira project. With the files tracker it is optional: it becomes the prefix of the item keys (`RUN` without it) |
| `git.branch` | The integration branch (the current branch), for example `develop`. Stories get their own branches from it and pull requests into it; the run never pushes it |

## 4. Write the files

- `sf-adsd.json`: the template `<plugin>/templates/run-folder/sf-adsd.json` with the values filled in. Check it with `"<plugin>/scripts/sf-adsd" edition`, which prints the three settings or names a wrong value.
- `.claude/settings.json`: run `"<plugin>/scripts/sf-adsd" settings`. It writes the plugin's settings, keeps everything already in the file (including its own allow and deny rules), and allows Salesforce CLI commands without asking only on the two org aliases from `sf-adsd.json`. Show the result. If an alias changes later, run it again.
  - If it fails with "Could not write .claude/settings.json" (Claude Code, or the sandbox it runs in, may not write that file), give the person the command it printed, with its full path, to run in a plain terminal in this folder: in a sandbox, a shell inside the sandbox (not on the host: the plugin is installed only inside the sandbox). `"<plugin>/scripts/sf-adsd" settings --print` shows what it will write. Wait for "done", then check the file.

## 5. Keep the run files out of git, then check

The run's own files are never committed: they must not travel into pull requests. Setup commits and pushes nothing.

1. Find the file with `git rev-parse --git-path info/exclude` (it also works in a worktree) and create its folder if missing. Add these lines to it (`.git/info/exclude`, a local list that is not part of the repo): `sf-adsd.json`, `.mcp.json`, `.sf-adsd/` (the run's local state: notes, logs and metrics, never committed), and `.claude/settings.json` only when `git ls-files --error-unmatch .claude/settings.json` fails (the file is not tracked; a repo that tracks its own settings file keeps it tracked). Check each line first with `grep -qxF '<line>' <that file>` and add only the ones that are missing, so a second run does not repeat them. Make sure the file ends with a newline before appending a missing line.
2. Run `<plugin>/scripts/sf-adsd preflight` and show the result. Fix what fails and run it again. An org login is `sf org login web --alias <alias>`, which the person runs themselves.
   - A run file that is already committed fails the check: the person removes it from git themselves (`git rm --cached <file>` and a commit), and setup then excludes it.
   - Preflight also checks that `origin` exists and is a GitHub repo, and that the integration branch matches `origin/<branch>`. With no `origin`, the person creates the GitHub repo and adds it (`git remote add origin <url>`); a stale branch is fixed with `git fetch` and `git pull --ff-only`. They run these themselves.

## 6. Tell the person what comes next

- Restart Claude Code in this folder and trust the folder, so the settings load.
- With the Jira tracker: type `/mcp`, choose `atlassian`, sign in, and pick the site. If no `atlassian` server is listed, copy `<plugin>/templates/run-folder/mcp.json` to `.mcp.json` in this folder and restart. With the files tracker there is nothing to sign in to.
- The person who runs the delivery then types `/sf-adsd:deliver <business request>`.
