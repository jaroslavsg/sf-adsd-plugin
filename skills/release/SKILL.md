---
name: release
description: Deploy-check stage of the sf-adsd process. Validates the run branch with a check-only deploy and local tests against the deploy-check org, pushes the branch and opens the pull request, then reports the run's totals. Use from the deliver skill after gate 3 is approved.
---

# Release: deploy check and pull request

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config.

1. `sf-adsd state stage-start release`.
2. Choose the target: `deployCheckOrgAlias` if set (`clean_org: true`), otherwise `orgAlias` (`clean_org: false`; say "not a clean-org check" in every report of the result).
3. Validate without deploying, with the `platform-deploy-validate` skill: source `force-app`, target the chosen alias, test level RunLocalTests. Never use a quick deploy.
4. Record it: `sf-adsd state event deploy_check '{"outcome":"<Succeeded|Failed>","org":"<alias>","clean_org":<true|false>,"tests":"<passed>/<run>","coverage":"<org-wide %>"}'`. If it failed, tell the person the top errors in plain words and stop: fixing them is a new build round (`/sf-adsd:build` with the errors, then `/sf-adsd:qa`).
5. Push the branch: `git push -u origin <git.branch>`. Gate 3's approval covers this push.
6. Open the pull request into `main` with `gh pr create --base main --head <git.branch>`: title `<EPIC-KEY>: <epic summary>`; body with the epic link, both Confluence pages, the story keys, the deploy check result, and the criteria that need a person. Record it: `sf-adsd state event pr '{"url":"<PR URL>"}'`.
7. `sf-adsd tokens`, then `sf-adsd state stage-end release done`.
8. `sf-adsd state stage-start done`, and show the run's totals with `/sf-adsd:status`.
