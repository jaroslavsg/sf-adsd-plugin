---
name: setup
description: Prepare a run folder for the sf-adsd delivery process. Writes sf-adsd.json and .claude/settings.json into a clone of the project repo on its run branch, checks readiness, and commits both files. For the person who prepares a run, not for the run itself.
disable-model-invocation: true
argument-hint: "[run branch]"
---

# Prepare a run folder

You are helping the person who prepares a delivery run. The current folder must be a clone of the project's Salesforce repo (it has `sfdx-project.json`). Use plain words: this person may not know Claude Code.

## 1. Find the plugin's files

The plugin root is `${CLAUDE_PLUGIN_ROOT}`. If that text is not a real path, find it with:

```bash
ls -d ~/.claude/plugins/cache/sf-adsd/sf-adsd/*/ | sort -V | tail -1
```

Call it `<plugin>`. The templates are in `<plugin>/templates/run-folder/`, and the CLI is `<plugin>/scripts/sf-adsd`.

## 2. Check the folder

- `sfdx-project.json` exists. Otherwise stop and say this is not a Salesforce project folder.
- The current branch is the run branch (the argument, if given). It must not be `main` or `master`. If the branch does not exist yet, ask before creating it with `git switch -c <branch>`.
- If `sf-adsd.json` already exists, show it and ask whether to change it or keep it.

## 3. Ask for the run's values

Ask one short question at a time, and show what you will write before writing it.

| Value | What it is |
| --- | --- |
| `orgAlias` | The Salesforce CLI alias of the org this run builds in (`sf org list` shows them) |
| `deployCheckOrgAlias` | The alias of a fresh org on the same baseline, used only for the final check-only deploy. It may be empty: the check then runs on the run org and is labelled "not a clean-org check" |
| `jira.site` | The Atlassian site, such as `yourcompany.atlassian.net` |
| `jira.projectKey` | The key of this run's own Jira project |
| `confluence.spaceKey` | The key of this run's own Confluence space |
| `git.branch` | The run branch (the current branch) |

## 4. Write the files

- `sf-adsd.json`: the template `<plugin>/templates/run-folder/sf-adsd.json` with the values filled in.
- `.claude/settings.json`: run `"<plugin>/scripts/sf-adsd" settings`. It writes the plugin's settings, keeps everything already in the file (including its own allow and deny rules), and allows Salesforce CLI commands without asking only on the two org aliases from `sf-adsd.json`. Show the result. If an alias changes later, run it again.

## 5. Check and commit

1. Run `<plugin>/scripts/sf-adsd preflight` and show the result. Fix what fails and run it again. An org login is `sf org login web --alias <alias>`, which the person runs themselves.
   - The release pushes the run branch to `origin` and opens a pull request into `main`, so preflight checks that `origin` exists, is a GitHub repo, and has `main`. Tell the person now, not at the end of a run: with no `origin`, create the GitHub repo and add it (`git remote add origin <url>`); with an empty repo or no `main`, push `main` first (`git push -u origin main`). They run these themselves.
2. Show `git diff --stat` and ask: "Commit these two files on <branch>?" Only on a yes, run `git add sf-adsd.json .claude/settings.json` and `git commit -m "Add delivery run settings"`. Do not push unless the person asks.

## 6. Tell the person what comes next

- Restart Claude Code in this folder and trust the folder, so the settings load.
- Type `/mcp`, choose `atlassian`, sign in, and pick the site. If no `atlassian` server is listed, copy `<plugin>/templates/run-folder/mcp.json` to `.mcp.json` in this folder and restart.
- The person who runs the delivery then types `/sf-adsd:deliver <business request>`.
