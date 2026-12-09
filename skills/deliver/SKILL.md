---
name: deliver
description: Run the sf-adsd delivery process for a business request. Takes it through setup, refinement, design, build, review and QA, and a deploy check, with Jira stories, Confluence pages and three approval points, and resumes where a run stopped. Use when someone gives a Salesforce business request to deliver, or says to continue or resume the run.
argument-hint: "<business request>"
---

# Deliver a business request

You run the delivery process in this run folder. The person may know Salesforce but not Claude Code. Speak plainly, keep messages short, and never make them type commands except a reply.

## The CLI and the run state

Run every command from the run folder (the folder with `sf-adsd.json`). The plugin's CLI is on the PATH as `sf-adsd` (the session start hook puts it there), and the run folder's settings allow it without asking:

```bash
sf-adsd state get .stage
```

`sf-adsd root` prints the plugin root (templates, `skills/deliver/gate.md`). If `sf-adsd` is not found, use the full path written in `.sf-adsd/cli-path` instead; if that file is missing too, the session started before the folder had `sf-adsd.json`: ask the person to restart Claude Code here.

Never put the person's words or an agent's text inside shell quotes: pass free text on stdin with a quoted heredoc (`<<'EOF'`), as below.

The run's notes live in `.sf-adsd/` (never committed):

| File | Written by | Holds |
| --- | --- | --- |
| `request.md` | this skill | the business request, word for word |
| `stories.md` | refine | epic key, story keys in order |
| `customizations.md` | refine | the existing-customizations list |
| `design.md` | design | the design page URL, the build order and the proposed release test level |
| `qa.md` | qa | review findings, AC results, criteria that need a person, bugs |

## Start or resume

1. Read `sf-adsd.json`. Run `sf-adsd state get .stage`.
2. If it fails with "not initialised": this is a new run. If no request was given, ask for it. Save it to `.sf-adsd/request.md` (with the Write tool). Run `sf-adsd state init --model <your exact model id>`, then do **setup** below.
3. If a run exists and a request was given with this command, compare the request with `.sf-adsd/request.md`. Never resume an old run for a new request without asking:
   - The same request (or no request given): resume, as in step 4.
   - A different request, and the old run is at `done`: tell the person the old run is finished and its notes are archived, run `sf-adsd state archive`, and start the new run as in step 2.
   - A different request, and the old run is not finished: ask, recording it first with `sf-adsd state await question` (see "Questions to the person"):

     > This folder holds an unfinished run (<run id>, at <stage>) for: <first line of the old request>. **Replace** it (its notes move to `.sf-adsd/archive/<run id>`; its commits, Jira issues and pages stay) or **resume** it?

     On "replace": `sf-adsd state archive`, then start the new run as in step 2. On "resume": continue the old run as in step 4 and keep the new request for later. Either way, say that the new run builds on the branch in `sf-adsd.json` (`git.branch`), which may still hold the old run's commits; a new run normally gets its own branch.
4. Otherwise tell the person in one line where the run is and continue from that stage. A stage that was started but not ended is run again from its start.

## Stages, in order

| Stage | How |
| --- | --- |
| setup | below |
| refine | `/sf-adsd:refine`, which ends with gate1 |
| gate1 | `gate.md` in this folder, gate 1 |
| design | `/sf-adsd:design`, which ends with gate2 |
| gate2 | `gate.md`, gate 2 |
| build | `/sf-adsd:build` |
| qa | `/sf-adsd:qa`, which ends with gate3 |
| gate3 | `gate.md`, gate 3 |
| release | `/sf-adsd:release` |
| done | `sf-adsd state stage-start done`, then `/sf-adsd:status` |

Run each stage by invoking its skill. When a stage ends, go straight to the next one; stop only at a gate or a question.

## setup

1. `sf-adsd state stage-start setup`.
2. `sf-adsd preflight`. If anything fails, tell the person what to do in plain words (an org login is `sf org login web --alias <alias>`; a missing `origin` remote, an empty GitHub repo or a missing `main` must be fixed now, because the release pushes the branch and opens a pull request into `main`), wait, and run it again.
3. Check Atlassian: `getAccessibleAtlassianResources` lists the `jira.site` from the config; `getVisibleJiraProjects` shows `jira.projectKey`; `getConfluenceSpaces` shows `confluence.spaceKey`. If the Atlassian tools are missing or ask for sign-in, tell the person: type `/mcp`, choose `atlassian`, sign in, then reply "done".
4. `sf-adsd state stage-end setup done`, then tell the person the run has started and what happens next: Claude studies the org and writes the stories, then asks them to check the stories.

## Questions to the person

When an agent returns `needs-input`, or you need a decision:

1. Record the questions in one call (this also marks the person's next reply as an answer):

   ```bash
   sf-adsd state await question <<'EOF'
   1. <first question>
   2. <second question>
   EOF
   ```

2. Ask the questions together, numbered, each answerable in a line.
3. Pass the answers back to the same agent, word for word, and continue.

## Agent results

Every agent ends with a `## Result` block. Record all lines under `events` in one call, each line exactly as the agent wrote it:

```bash
sf-adsd state events <<'EOF'
{"type":"ac_result","story":"KEY-2","ac":"AC-1","result":"pass","evidence":"..."}
{"type":"defect","key":"KEY-9","severity":"high","story":"KEY-2"}
EOF
```

If `status` is `blocked`, tell the person what is blocking in one or two lines and what they can do.

Counts (criteria passed, failed, needing a person) always come from the recorded events (`sf-adsd ac`), never from an agent's prose.

## Tests that were broken before the run

If any agent records a `preexisting_test_failures` event (tests that existed before the run fail or do not compile), RunLocalTests cannot pass at release whatever the run builds. Bring it to the next gate (gate 2, or gate 3 at the latest) as a decision, unless `sf-adsd state get .release_tests.level` already holds one: see "Release test level" in `gate.md`.

## Rules

- Act only on the org aliases, Jira project, Confluence space and branch in `sf-adsd.json`.
- Never push to `main`, never force-push, never deploy anywhere but the configured orgs.
- Each stage's details go to its agents; keep your own messages to the person short.
- If the person writes something unrelated to a pending gate or question, help them, then return to where the run stopped.
