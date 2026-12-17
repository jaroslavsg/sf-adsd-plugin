# Running in a sandbox

This guide is for running Claude Code and the plugin in a Docker sandbox (for example `sbx`) on a Windows or macOS host. It adds to [run-preparer.md](run-preparer.md).

Each command block says where it runs:

- **Git Bash on the host:** Git for Windows' bash, or Terminal on macOS.
- **PowerShell on the host:** only where the command differs from Git Bash.
- **a sandbox shell:** a shell inside the sandbox, for example `ssh <sandbox>.sbx`. This is not Claude Code.

Commands for cmd are not given: on Windows, use Git Bash.

## What is different in a sandbox

Company sandboxes are often locked down. The plugin meets these limits:

| Limit | What it means for a run |
| --- | --- |
| A project folder shared from the host has a read-only `.git` (direct mode) | Git reads work, but branches, commits, fetch and pull do not. Git may even print `Switched to a new branch` and change nothing. The run needs a branch and a commit per story, so **the run folder must be a clone on the sandbox's own disk** (below). Preflight checks this (`git writable`) |
| Claude Code may not read `~/.sf` or `~/.sfdx` | `sf` commands still work. Preflight reads the org's state from `sf org display --json` |
| Claude Code may not write `.claude/settings.json` | Setup prints a command to run in a sandbox shell |
| `git push`, `npm install` and destructive `sf` commands ask first | Expected: the run pushes story branches and asks you each time |
| No GitHub login in the sandbox, and SSH (port 22) blocked | Use HTTPS and give the sandbox a GitHub token (below) |

## 1. Give the sandbox a GitHub login

You need it to install the plugin from its marketplace repo, to clone the project, to push story branches and to open pull requests.

Log in to GitHub on the host first. In Git Bash on the host (the same command works in PowerShell):

```bash
gh auth login
```

Then pass the host's token to the sandbox. In Git Bash on the host (the same command works in PowerShell; `<sandbox>` is your sandbox's name):

```bash
sbx secret set github --sandbox <sandbox> --command "gh auth token"
```

Use `-g` instead of `--sandbox <sandbox>` to give the token to every sandbox. `--command` lets `sbx` read the token itself. Do not paste the token into the command with a `$( )` substitution: that does not work in cmd or PowerShell. If your `sbx` version has different options, see `sbx secret set --help`.

If the repos belong to a GitHub organization with single sign-on (SSO), authorize the token for that organization on GitHub (your profile → Settings → Applications, or the token's **Configure SSO**). Otherwise clones and pushes fail with a 403.

Then check the login and make git use it. In a sandbox shell:

```bash
gh auth status
gh auth setup-git
```

## 2. Install the plugin

In a sandbox shell, in the folder you will run in (step 3), use the marketplace repo named in the [README](../README.md) as an HTTPS URL, so it does not need SSH:

```bash
claude plugin marketplace add https://github.com/<owner>/<marketplace repo>.git
claude plugin install sf-adsd@sf-adsd --scope project
```

## 3. Make the run folder a clone on the sandbox's disk

In a sandbox shell (`<owner>/<repo>` is the project's Salesforce repo, and `develop` its integration branch):

```bash
mkdir -p ~/work
git clone https://github.com/<owner>/<repo>.git ~/work/<repo>
cd ~/work/<repo>
git switch develop
```

If `develop` does not exist on GitHub yet, create and push it once, in the same sandbox shell:

```bash
git switch -c develop
git push -u origin develop
```

Open `~/work/<repo>` in Claude Code and type `/sf-adsd:setup`. The run's work reaches you through GitHub: story branches and pull requests. Pull them into the shared folder on the host when you want them there.

## 4. If setup cannot write `.claude/settings.json`

Setup prints a command with the plugin's full path. The plugin is installed only inside the sandbox, so run that command there and not on the host. In a sandbox shell, in the run folder:

```bash
'<the full path setup printed>/scripts/sf-adsd' settings
```

## Preparing a shared folder from the host

You need this only if you keep the run in a folder shared from the host, and only for git steps the sandbox cannot do there. The run itself still needs a clone with a writable `.git` (step 3).

For a new clone, in Git Bash on the host (the same commands work in PowerShell):

```bash
git config --global core.autocrlf false
git clone https://github.com/<owner>/<repo>.git
```

`core.autocrlf false` keeps line endings as they are in the repo. Without it, Git for Windows changes them, and every Salesforce file shows as changed inside the sandbox.

An existing folder (for example one made with `sf project generate`, then given the GitHub remote) usually has untracked files that are also on `origin/develop`, so `git switch develop` fails with "untracked working tree files would be overwritten". Instead, in Git Bash on the host, in that folder (the same commands work in PowerShell):

```bash
git config core.autocrlf false
git fetch origin
git reset origin/develop
git branch -M develop
git branch -u origin/develop
git status
```

Read what `git status` lists. Files shown as modified differ from `origin/develop`. Bring them back to `origin/develop` with `git restore <file>`, or `git restore .` for all of them (this discards your local changes to those files). Untracked files stay.

## Files that are never committed

The run keeps these out of git with `.git/info/exclude` (setup adds them):

- `sf-adsd.json`
- `.mcp.json`
- `.claude/settings.json`, when the repo does not track its own
- `.sf-adsd/`: the run's local state (notes, logs, metrics). Copy it somewhere before you delete the clone if you want to keep the run's records.
