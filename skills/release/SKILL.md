---
name: release
description: Deploy-check stage of the sf-adsd process. Validates the run branch with a check-only deploy and the agreed test level (local tests by default) against the deploy-check org, pushes the branch and opens the pull request, then reports the run's totals. Use from the deliver skill after gate 3 is approved.
---

# Release: deploy check and pull request

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config.

1. `sf-adsd state stage-start release`.
2. Choose the target: `deployCheckOrgAlias` if set (`clean_org: true`), otherwise `orgAlias` (`clean_org: false`; say "not a clean-org check" in every report of the result).
3. Choose the test level: `sf-adsd state get .release_tests.level`. Empty means RunLocalTests. RunSpecifiedTests was agreed at a gate because tests that existed before the run cannot pass: use the classes in `sf-adsd state get '(.release_tests.tests // []) | join(",")'`, or, when that is empty, the run's own test classes (`sf-adsd test-classes --comma`). If RunSpecifiedTests was agreed but the run has no test classes, tell the person and ask which tests to run.
4. Validate without deploying, with the `platform-deploy-validate` skill: source `force-app`, target the chosen alias, the test level from step 3 (`--test-level RunSpecifiedTests --tests <classes>` or `--test-level RunLocalTests`). Never use a quick deploy.
5. Record it: `sf-adsd state event deploy_check '{"outcome":"<Succeeded|Failed>","org":"<alias>","clean_org":<true|false>,"test_level":"<level, with the classes for RunSpecifiedTests>","tests":"<passed>/<run>","coverage":"<org-wide %>"}'`.
   - If it failed only because tests that existed before the run fail, and no level was agreed: do not stop. Ask the person, as a question (`sf-adsd state await question`), whether to validate with the run's own test classes instead (RunSpecifiedTests); on a yes record it with `sf-adsd state test-level RunSpecifiedTests` (the reason on stdin) and go back to step 3.
   - If it failed for any other reason, tell the person the top errors in plain words and stop: fixing them is a new build round (`/sf-adsd:build` with the errors, then `/sf-adsd:qa`).
6. Push the branch: `git push -u origin <git.branch>`. Gate 3's approval covers this push.
7. Open the pull request into `main` with `gh pr create --base main --head <git.branch>`: title `<EPIC-KEY>: <epic summary>`; body with the epic link, both Confluence pages, the story keys, the deploy check result with its test level (for RunSpecifiedTests: which classes ran, and why not all local tests, naming the older failing classes), and the criteria that need a person. Record it: `sf-adsd state event pr '{"url":"<PR URL>"}'`.
8. `sf-adsd tokens`, then `sf-adsd state stage-end release done`.
9. `sf-adsd state stage-start done`, and show the run's totals with `/sf-adsd:status`.
