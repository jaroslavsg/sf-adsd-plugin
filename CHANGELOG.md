# Changelog

## 0.1.0 (2026-12-09)

First version.

- `/sf-adsd:deliver` runs refine, design, build, review and QA, and the deploy check, with three approval points; it resumes a stopped run.
- Eight agents: analyst, architect, configuration, Apex and LWC developers, reviewer, QA, technical writer.
- Jira and Confluence through Atlassian's remote MCP server.
- Run records: stage times, human messages by kind, approval rounds, questions, failed deploys, hand edits, acceptance-criteria results, defects, tests, deploy check, pull request, token use (`/sf-adsd:status`).
- `/sf-adsd:setup` and run-folder templates for the person preparing a run.
