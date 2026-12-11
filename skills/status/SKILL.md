---
name: status
description: Show where the sf-adsd run is and its numbers so far — stage times, human messages by kind, approval rounds, failed deploys, hand edits, acceptance criteria results, defects, tests, deploy check and Claude's token use. Use when someone asks how the run is going or for the run's results.
---

# Run status

From the run folder, run:

```bash
sf-adsd tokens >/dev/null; sf-adsd status
```

If `sf-adsd` is not found, use the full path written in `.sf-adsd/cli-path`.

Show the output as it is, in a code block. Under it, in two or three plain sentences: where the run is now, what happens next, and anything that needs the person (an open gate, a question, criteria that need a person, open bugs).

The numbers are raw counts for the run record. Human messages: "steering" counts messages the person sent without being asked; "answer" counts replies to Claude's questions; "gate" counts replies at approval points; "command" counts slash commands; "shell" counts commands the person ran with "!". Subagent hand-backs are messages the harness writes when an agent finishes; they are counted apart and are not the person's.

"Hand edits" counts files changed outside Claude's work: files that differ when the person sends a message from how Claude's last turn or the last subagent hand-back left them. A change a background agent makes while the person is typing can still be counted. "AC" counts the latest recorded result per criterion. "Tests" tells failures in the run's own test classes from failures in tests that existed before the run; "Release test level" is the level agreed at a gate (RunLocalTests unless one was agreed).

"Gate rounds" counts the person's replies at each of the five gates (gate1 to gate5). "PRs opened" counts the branches the run opened pull requests for, "Dropped stories" lists stories whose pull request was closed without merging, and "Sync deploys after merges" counts the deploys of merged work to the run org and how many failed. "Jira history" is what the analyst read from earlier Jira work, or "not recorded".
