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

The numbers are raw counts for the run record. "steering" counts messages the person sent without being asked; "answer" counts replies to Claude's questions; "gate" counts replies at approval points; "command" counts slash commands.
