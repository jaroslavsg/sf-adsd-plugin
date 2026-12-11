---
name: release
description: Deploy-check stage of the sf-adsd process. Validates what the run changed on the up-to-date integration branch with a check-only deploy and the agreed test level (local tests by default) against the deploy-check org, then opens gate 5. Pushes nothing and opens no pull request. Use from the deliver skill after gate 4 is approved.
---

# Release: deploy check

`sf-adsd` is the plugin's CLI and `sf-adsd root` prints its folder (see the deliver skill); run from the run folder. Read `sf-adsd.json` for the config.

1. `sf-adsd state stage-start release`.
2. Bring the run folder to what was merged at gates 3 and 4. Run these as separate commands: `git switch <git.branch>`, then `git pull --ff-only`. The release pushes nothing and opens no pull request: the integration branch reaches `main` only when people promote it themselves. If either command fails (uncommitted changes, a diverged branch), tell the person what git said and stop; do not stash, reset or force anything.
3. Choose the target: `deployCheckOrgAlias` if set (`clean_org: true`), otherwise `orgAlias` (`clean_org: false`; say "not a clean-org check" in every report of the result).
4. Choose the test level: `sf-adsd state get .release_tests.level`. Empty means RunLocalTests. RunSpecifiedTests was agreed at a gate because tests that existed before the run cannot pass: use the classes in `sf-adsd state get '(.release_tests.tests // []) | join(",")'`, or, when that is empty, the run's own test classes (`sf-adsd test-classes --comma`). If RunSpecifiedTests was agreed but the run has no test classes, tell the person and ask which tests to run.
5. Validate without deploying, with the `platform-deploy-validate` skill. What to validate is what the run changed on the integration branch: `git diff --name-only --diff-filter=AMR <build base>..HEAD -- force-app`, where the build base is `sf-adsd state get .stages.build.base_sha`. Use those files as the source, the chosen alias as the target, and the test level from step 4 (`--test-level RunSpecifiedTests --tests <classes>` or `--test-level RunLocalTests`). If the list is empty, nothing changed under `force-app`: ask the person as a question (`sf-adsd state await question`, as the deliver skill's "Questions to the person" says) with two choices: validate all of `force-app`, or stop and report that nothing changed. Never use a quick deploy.
6. Record it: `sf-adsd state event deploy_check '{"outcome":"<Succeeded|Failed>","org":"<alias>","clean_org":<true|false>,"test_level":"<level, with the classes for RunSpecifiedTests>","tests":"<passed>/<run>","coverage":"<org-wide %>"}'`.
   - If it failed only because tests that existed before the run fail, and no level was agreed: do not stop. Ask the person, as a question (`sf-adsd state await question`), whether to validate with the run's own test classes instead (RunSpecifiedTests); on a yes record it with `sf-adsd state test-level RunSpecifiedTests` (the reason on stdin) and go back to step 4.
   - If it failed for any other reason, tell the person the top errors in plain words and stop: fixing them is a new build round (`/sf-adsd:build` with the errors, then `/sf-adsd:qa`).
7. `sf-adsd state stage-end release done`, then open gate 5 through `gate.md` in the deliver skill's folder (`gate5`). Show the deploy check result, its org and test level in the gate message. The run's totals, the token count and the `done` stage come after the person approves gate 5: the deliver skill does them.
