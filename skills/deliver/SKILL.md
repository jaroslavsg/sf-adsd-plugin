---
name: deliver
description: Run the sf-adsd delivery process for a business request. Takes it through setup, refinement, design, build, review and QA, and a deploy check, with Jira stories, Confluence pages and five approval points (after refine, design, build, review and QA, and the deploy check), and resumes where a run stopped. Use when someone gives a Salesforce business request to deliver, or says to continue or resume the run.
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

**The config.** Where a stage skill or an agent gets "the config", give it `sf-adsd.json` together with the run's Confluence space and parent page id from the run state (`sf-adsd state get .confluence.space`, `sf-adsd state get .confluence.parent_page_id`). `sf-adsd.json` holds no Confluence space: the person names it at the start of each run. `git.branch` is the integration branch: each story gets its own branch from it and a pull request into it, which the developer merges.

**The edition.** `sf-adsd edition` prints the run folder's three settings from `sf-adsd.json`; give them to every stage skill and agent with the config:

- `edition`: `full` (every stage), `build` (starts from stories the person already has: no refinement and no deploy check) or `plan` (refinement and design only: no code, no branches). `sf-adsd stages` lists the edition's stages in order; `sf-adsd stages next <stage>` prints the stage that follows.
- `tracker`: `jira`, or `files`: no Jira and no Confluence. Read `tracker-files.md` in this folder before the first stage, and pass its path (`<plugin root>/skills/deliver/tracker-files.md`) to every agent: it maps each Jira and Confluence step to the `sf-adsd item` and `sf-adsd page` commands.
- `git.mode`: `pr` (story branches pushed with pull requests), or `local`: story branches are committed in this folder only, nothing is pushed and GitHub is not used. The person merges each branch into the integration branch at gates 3 and 4.

Never put the person's words or an agent's text inside shell quotes: pass free text on stdin with a quoted heredoc (`<<'EOF'`), as below.

The run's notes live in `.sf-adsd/` (never committed):

| File | Written by | Holds |
| --- | --- | --- |
| `request.md` | this skill | the business request, word for word |
| `stories.md` | refine, or intake | epic key, story keys in order |
| `customizations.md` | refine, or intake | the existing-customizations list |
| `design.md` | design | the design page URL, the technical story keys (`technical_stories`), the build order, the `## Branch plan`, the `diagrams` line and the proposed release test level |
| `qa.md` | qa | review findings, AC results, criteria that need a person, bugs |

## Start or resume

1. Read `sf-adsd.json`. Run `sf-adsd state get .stage`.
2. If it fails with "not initialised": this is a new run. If this session already holds other work (a long conversation before the request), suggest once that the person starts the run in a fresh session (`/clear`, then the same request): every step of a run re-reads the whole conversation, so a long one makes each step costlier. Go on if they prefer to stay. If no request was given, ask for it. Save it to `.sf-adsd/request.md` (with the Write tool). Run `sf-adsd state init --model <your exact model id>`, then do **setup** below.
3. If a run exists and a request was given with this command, compare the request with `.sf-adsd/request.md`. Never resume an old run for a new request without asking:
   - The same request (or no request given): resume, as in step 4.
   - A different request, and the old run is at `done`: tell the person the old run is finished and its notes are archived, run `sf-adsd state archive`, and start the new run as in step 2.
   - A different request, and the old run is not finished: ask, recording it first with `sf-adsd state await question` (see "Questions to the person"):

     > This folder holds an unfinished run (<run id>, at <stage>) for: <first line of the old request>. **Replace** it (its notes move to `.sf-adsd/archive/<run id>`; its commits, Jira issues and pages stay) or **resume** it?

     On "replace": `sf-adsd state archive`, then start the new run as in step 2. On "resume": continue the old run as in step 4 and keep the new request for later. Either way, say that the new run's story branches start from the integration branch (`git.branch` in `sf-adsd.json`), which holds whatever of the old run was merged, and that the old run's open pull requests stay open until someone merges or closes them.
4. Otherwise tell the person in one line where the run is and continue from that stage. A stage that was started but not ended is run again from its start.

## Stages, in order

The full edition's stages are below; the run's own are those `sf-adsd stages` prints (the build edition has `intake` instead of `refine` and `gate1`, and ends after `gate4`; the plan edition ends after `gate2`).

| Stage | How |
| --- | --- |
| setup | below |
| intake | below (build edition only), with no gate |
| refine | `/sf-adsd:refine`, which ends with gate1 |
| gate1 | `gate.md` in this folder, gate 1 |
| design | `/sf-adsd:design`, which ends with gate2 |
| gate2 | `gate.md`, gate 2 |
| build | `/sf-adsd:build`, which ends with gate3 |
| gate3 | `gate.md`, gate 3 |
| qa | `/sf-adsd:qa`, which ends with gate4 |
| gate4 | `gate.md`, gate 4 |
| release | `/sf-adsd:release`, which ends with gate5 |
| gate5 | `gate.md`, gate 5 |
| done | `sf-adsd tokens` (show the person its weighted totals by stage and agent, and the largest tool results), `sf-adsd state stage-start done`, then `/sf-adsd:status` |

Run each stage by invoking its skill. When a stage ends, go straight to the next one (`sf-adsd stages next <stage>`, never the next row of this table); stop only at a gate or a question.

## setup

1. `sf-adsd state stage-start setup`.
2. `sf-adsd preflight`. If anything fails, tell the person what to do in plain words (an org login is `sf org login web --alias <alias>`; the `origin` remote, the integration branch on it, and a local integration branch that matches `origin` must be fixed now, because every story branch starts from it and every pull request goes into it), wait, and run it again.
3. With `tracker files`, skip steps 3 to 5 (no Atlassian and no Confluence space) and go to step 6. Otherwise, check Atlassian: `getAccessibleAtlassianResources` lists the `jira.site` from the config; `searchJiraIssuesUsingJql` with `project = <jira.projectKey>` and `maxResults: 1` runs without an error (an error means the project is missing or not visible). Use only the tools of this plugin's own `atlassian` server, never another Atlassian connector, here and in every stage. If the Atlassian tools are missing or ask for sign-in, tell the person: type `/mcp`, choose `atlassian`, sign in, then reply "done".
4. The Confluence space. If `sf-adsd state get .confluence.parent_page_id` already prints an id (setup is being resumed), skip to step 6. Otherwise look for the space the previous run in this folder used: find `.sf-adsd/archive/*/state.json` with the Glob tool, and read the one with the newest run id (the folder names sort by time) with the Read tool; its `confluence.space` is the suggestion. Ask, as a question (record it with `sf-adsd state await question` first):

   > Which Confluence space should this run's pages go to? Reply with its key<, or **ok** for `<previous key>`, the space the last run used>.

   Offer the previous key only as a suggestion; never use it without the person's reply.
5. Check the space with `executeRead`, `name: "getConfluenceSpace"`, `inputs: {"spaceIdOrKey": "<key>"}`; keep its numeric id. If it does not exist, say so and ask again. Then create the run's parent page in the space root with `createConfluenceContent` (`contentType: "page"`, `parent: {"spaceId": "<numeric space id>"}`): title `<run id>: <first line of the request>` (`sf-adsd state get .run_id`), HTML body of one paragraph saying it holds the pages of this sf-adsd run and is renamed after the epic at refinement. If the page cannot be created, tell the person the run user cannot write in that space and ask for another key or for access. Record both: `sf-adsd state confluence <space key> <page id>`.
6. `sf-adsd state stage-end setup done`, then tell the person the run has started, its edition in a few words, and what happens next: in the full and plan editions Claude studies the org and writes the stories, then asks them to check the stories; in the build edition Claude reads their stories, then writes the design.

## intake

The build edition's first stage: the stories already exist, so there is no refinement and no gate 1.

1. `sf-adsd state stage-start intake`.
2. Find the stories. If the request names them (an epic key or story keys with the Jira tracker; a file path or pasted stories with the files tracker), use those. Otherwise ask, as a question (`sf-adsd state await question`): "Which stories should this run build? Reply with the epic key or the story keys" (Jira), or "Reply with the path of a Markdown file with the stories and their acceptance criteria, or paste them" (files).
3. Read them:
   - Jira: `searchJiraIssuesUsingJql` with `parent = <EPIC>` (or `key in (<keys>)`), fields summary, description, status; keep their order by key. Add the label `sf-adsd` to each with `editJiraIssue`, so later steps find them.
   - Files: create the epic (`sf-adsd item add epic --label sf-adsd <first line of the request>`, the request as its body), then one story per story in the file or text, in order (`sf-adsd item add story --parent <EPIC> --label sf-adsd <summary>`), its text word for word as the body.
4. Every story needs acceptance criteria: QA checks only those. List the stories without any and ask, as a question, whether to go on without them, or for the criteria.
5. Write `.sf-adsd/stories.md` (the epic key, the story keys in order) and `.sf-adsd/customizations.md` with one line: `Not studied: the build edition starts from existing stories; the architect studies the org and the existing configuration.`
6. `sf-adsd state stage-end intake done`, and go on with the design.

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

If any agent records a `preexisting_test_failures` event (tests that existed before the run fail or do not compile), RunLocalTests cannot pass at release whatever the run builds. Bring it to the next gate (gate 2 or 3, or gate 4 at the latest) as a decision, unless `sf-adsd state get .release_tests.level` already holds one: see "Release test level" in `gate.md`.

## Rules

- Act only on the org aliases, Jira project and integration branch in `sf-adsd.json`, and on the Confluence space in `sf-adsd state get .confluence.space`.
- Never merge a pull request or, with `git.mode local`, a story branch (the developer merges them at gates 3 and 4), never push the integration branch or `main`, never force-push, never deploy anywhere but the configured orgs. With `git.mode local`, never push at all.
- Each stage's details go to its agents; keep your own messages to the person short.
- If the person writes something unrelated to a pending gate or question, help them, then return to where the run stopped.
