# The files tracker

Use this file when `sf-adsd edition` prints `tracker files`. There is then no Jira and no Confluence: the run keeps its epic, stories and bugs, and its pages, in `.sf-adsd/tracker/` with the `sf-adsd item` and `sf-adsd page` commands. Wherever a skill, an agent or a template says to do something in Jira or Confluence, do it as below. Everything else stays as written: the same steps, keys, labels, statuses, page structure and results.

Run the commands from the run folder. Pass text (a body, a comment, a page) on stdin with a quoted heredoc (`<<'EOF'`), never in shell quotes.

## Jira

| In Jira | With the files tracker |
| --- | --- |
| Check the site and project (setup) | Nothing to check |
| Create an epic, story or bug (with its parent and the `sf-adsd` label) | `sf-adsd item add <epic\|story\|bug> --parent <KEY> --label sf-adsd <summary> <<'EOF'` the description, acceptance criteria included `EOF`. It prints the new key |
| Find issues: a JQL search by project, type, parent, label or status | `sf-adsd item list [--type story] [--parent <EPIC>] [--label sf-adsd] [--status "To Do"]` |
| Find issues by summary (for example `summary ~ "Technical:"`) | `sf-adsd item list --parent <EPIC>`, then read the summaries |
| Read an issue | `sf-adsd item get <KEY>` |
| Edit an issue's summary or description | `sf-adsd item update <KEY> [--summary <new summary>] <<'EOF'` the whole new description `EOF` |
| Comment on an issue | `sf-adsd item comment <KEY> <<'EOF'` the comment `EOF` |
| Move an issue to a status | `sf-adsd item status <KEY> <status>`, with the status names the steps use: To Do, In Progress, In Review, Done |
| Link two issues | Name the other key in the description or a comment |
| The Jira history (done and open work) | There is none in Jira. Read what earlier runs left: `docs/sf-adsd/*/` in the repo (each run's exported items and pages) and `.sf-adsd/archive/*/tracker/`. Report `jira_history` with the counts you found there, and say where they came from |
| A link to an issue or a JQL search (gates, PR bodies) | The key, and `sf-adsd item list --parent <EPIC>` for the list. Use `Story: <KEY>` in a pull request body instead of a Jira URL |

## Confluence

| In Confluence | With the files tracker |
| --- | --- |
| The run's space and parent page | None: skip every step that asks for, checks, creates or renames them |
| Create or update a page | `sf-adsd page put <name> <<'EOF'` the whole page, in Markdown `EOF`. Names: `technical-design` (the design), `how-it-works` (the page for people). A rerun replaces the page, so no snapshot token is needed |
| Read a page | `sf-adsd page get <name>` |
| Search the space | `sf-adsd page list`, and `docs/sf-adsd/*/pages/` in the repo for earlier runs |
| The content format guide, storage format or HTML | Not needed: pages are Markdown. Keep the structure of the templates in `templates/confluence/` |
| A diagram | Render it with `sf-adsd diagram` as usual and put the image link on the page, then the source in a fenced `mermaid` block (instead of a collapsible section) |
| A page URL (in results, `.sf-adsd/design.md`, gates, PR bodies) | Its file: `.sf-adsd/tracker/pages/<name>.md` |

The architect still writes `.sf-adsd/design-page.md` (the developers read their sections from it), then saves the same text as the `technical-design` page.

## At the end of the run

The tracker lives in `.sf-adsd/`, which is never committed. In the full and build editions, the qa stage exports it on the docs branch to `docs/sf-adsd/<EPIC>/` with `sf-adsd item export`, so the stories, bugs and pages reach the repo through the docs pull request. In the plan edition nothing is committed: say at the last gate where the items and pages are (`.sf-adsd/tracker/`), and that `sf-adsd item export <dir>` writes them as Markdown.
