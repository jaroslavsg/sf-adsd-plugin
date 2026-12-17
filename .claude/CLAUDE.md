# sf-adsd plugin

A Claude Code plugin that takes a Salesforce business request through refine, design, build, review & QA and a deploy check. See [README.md](../README.md) for what it does and [docs/run-preparer.md](../docs/run-preparer.md) for how a run folder is set up.

This file lives in `.claude/`, not the repo root: `claude plugin validate --strict` fails on a `CLAUDE.md` at a plugin's root.

## Layout

| Path | What it is |
| --- | --- |
| `scripts/sf-adsd` | The CLI: run state, hooks, metrics, preflight, settings. Sources every `scripts/lib/*.sh` |
| `scripts/lib/*.sh` | `run.sh` shared helpers, `config.sh` (edition, tracker, git mode; `sf-adsd edition`, `sf-adsd stages`), `state.sh`, `hooks.sh`, `metrics.sh`, `prs.sh` (also `git.mode local`), `tracker.sh` (the files tracker: `sf-adsd item`, `sf-adsd page`), `preflight.sh`, `diagram.sh`, `settings.sh` |
| `hooks/hooks.json` | The plugin's hooks: they call `sf-adsd hook <prompt\|edit\|stop\|session-start>` and act only inside a run folder |
| `skills/<name>/SKILL.md` | `deliver` (orchestrator, with `gate.md`), the stage skills `refine`, `design`, `build`, `qa`, `release`, plus `status` and `setup` |
| `agents/sf-*.md` | The eight delivery subagents |
| `templates/` | Run-folder `settings.json`, `sf-adsd.json` and `mcp.json`; Jira and Confluence page templates |
| `tests/` | `run-tests.sh`, one section per file in `tests/cases/`, fake `sf` and `gh` in `tests/fake-bin/` |

## Rules for scripts

- bash 3.2 and jq only: the plugin runs on teammates' Macs with the system `/bin/bash`. No associative arrays, `mapfile`/`readarray`, `${var,,}`/`${var^^}`, `|&`, `&>>`, negative array indexes or `declare -n`.
- macOS tools are BSD: no GNU-only flags (`sed -i` without a suffix argument, `date -d`, `readlink -f`, `grep -P`, `stat -c`).
- Paths may contain spaces (the tests use a run folder named `run folder with spaces`): quote every expansion.
- Hook entry points always exit 0 and stay silent outside a run folder; a hook must never break someone's session.

## Rules for skills, agents and templates

- This repo is public: nothing in files, file names, commit messages or tags may name a particular client project, org, site or evaluation.
- Skills, agents and templates stay generic: no words from a particular project or org (the 60-agents test fails on any).
- Skills call the CLI by name (`sf-adsd ...`) and never name a server-prefixed MCP tool (`mcp__...`).
- Every agent has frontmatter `name` (same as its file), `description` and `model`, and the sections `## Role`, `## Inputs`, `## Steps`, `## Rules`, `## Result`. `sf-qa`, `sf-tech-writer` and `sf-config-dev` run on `sonnet`, the rest on `inherit`. Analyst, architect, reviewer and QA cannot edit files.
- Editions: the defaults (`edition: full`, `tracker: jira`, `git.mode: pr`) must behave as before. Skills and agents branch on `sf-adsd edition`; Jira and Confluence steps for `tracker: files` live in one place, `skills/deliver/tracker-files.md`, not in each file.
- A change to `templates/run-folder/` reaches every later run. Runs are compared with each other, so say in the CHANGELOG what changed for a run.

## Checking a change

```bash
tests/run-tests.sh              # all sections, about 15 s
tests/run-tests.sh 20-hooks     # one section
claude plugin validate . --strict
```

A project hook (`.claude/hooks/check-edit.sh`) runs after every Edit or Write here: a `/bin/bash -n` syntax check for scripts, `jq` for JSON, the test section that covers the file, and `claude plugin validate` for skills, agents and manifests. When it reports a failure, fix it before you finish; part-way through a change that spans several files, a failure can be expected. The hook's checks catch syntax only: bash 4 features in code that parses are still yours to avoid.

A test that needs `sf` or `gh` behaviour gets it from a scenario file for the fakes in `tests/fake-bin/`; tests never reach a real org or GitHub.

## Releasing

- Bump `version` in `.claude-plugin/plugin.json` and add a dated entry at the top of `CHANGELOG.md` (newest first, what changed for the person running a delivery).
- Full tests and `claude plugin validate . --strict` must pass.
- Commits in this repo use the GitHub noreply author (already set in the repo's git config); keep it.
- Work goes on a branch and reaches `main` through a pull request.
