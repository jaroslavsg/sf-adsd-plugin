# sf-adsd settings: writes the run folder's .claude/settings.json from the template and sf-adsd.json.
S="$PLUGIN/templates/run-folder/settings.json"
check "the template does not allow every sf command" '! jq -e ".permissions.allow | index(\"Bash(sf *)\")" "$S" >/dev/null'
check "the template does not allow every gh pr command" '! jq -e ".permissions.allow | index(\"Bash(gh pr *)\")" "$S" >/dev/null'
check "the template allows creating and viewing a PR" 'jq -e "(.permissions.allow | index(\"Bash(gh pr create*)\")) and (.permissions.allow | index(\"Bash(gh pr view*)\"))" "$S" >/dev/null'
check "the template denies merging a PR" 'jq -e ".permissions.deny | index(\"Bash(gh pr merge*)\")" "$S" >/dev/null'
check "the template allows the CLI" 'jq -e ".permissions.allow | index(\"Bash(sf-adsd *)\")" "$S" >/dev/null'

new_run_folder
mkdir -p "$RUN/.claude"
cat > "$RUN/.claude/settings.json" <<'JSON'
{"model":"keep-me","permissions":{"allow":["Bash(npm run lint)","Bash(git status*)"],"deny":["Bash(rm -rf*)"]},"enabledPlugins":{"x@y":true}}
JSON
run /dev/null bash -c 'cd "$1" && "$2" settings' _ "$RUN" "$CLI"
expect "settings writes the file" 0 ".claude/settings.json"
R="$RUN/.claude/settings.json"
check "settings keep the repo's own allow and deny rules" 'jq -e "(.permissions.allow | index(\"Bash(npm run lint)\")) and (.permissions.deny | index(\"Bash(rm -rf*)\"))" "$R" >/dev/null'
check "settings keep other keys and plugins" 'jq -e ".model == \"keep-me\" and .enabledPlugins[\"x@y\"] and .enabledPlugins[\"sf-adsd@sf-adsd\"]" "$R" >/dev/null'
check "settings add the template rules once" '[[ "$(jq "[.permissions.allow[] | select(. == \"Bash(git status*)\")] | length" "$R")" == 1 ]] && jq -e ".permissions.deny | index(\"Bash(git push --force*)\")" "$R" >/dev/null'
check "settings allow sf only on the run's orgs" 'jq -e "[\"Bash(sf * --target-org practice-org)\", \"Bash(sf * --target-org practice-org *)\", \"Bash(sf * -o practice-org *)\", \"Bash(sf * --target-org=practice-org *)\", \"Bash(sf * --target-org practice-check *)\"] - .permissions.allow == []" "$R" >/dev/null'
check "settings allow no sf rule that matches a longer alias" '! jq -e ".permissions.allow[] | select(test(\"practice-org\\\\*\"))" "$R" >/dev/null'
check "settings allow switching to the run's integration branch" 'jq -e ".permissions.allow | index(\"Bash(git switch run/test)\")" "$R" >/dev/null'
check "settings allow no switch rule for any run/ branch" '! jq -e ".permissions.allow | index(\"Bash(git switch run/*)\")" "$R" >/dev/null'
run /dev/null bash -c 'cd "$1" && "$2" settings' _ "$RUN" "$CLI"
check "settings can run twice without duplicates" '[[ "$(jq ".permissions.allow | length" "$R")" == "$(jq ".permissions.allow | unique | length" "$R")" ]]'
check "settings deny pushes of the run's integration branch" 'jq -e ".permissions.deny | index(\"Bash(git push*run/test*)\")" "$R" >/dev/null'
# git.branch empty, missing or not a plain ref: no switch allow and no branch push deny.
for BR in '"git":{"branch":""}' '"x":1' '"git":{"branch":"run/*"}' '"git":{"branch":"a b"}' '"git":{"branch":"a:b"}'; do
  new_run_folder
  printf '{"orgAlias":"practice-org",%s}\n' "$BR" > "$RUN/sf-adsd.json"
  run /dev/null bash -c 'cd "$1" && "$2" settings' _ "$RUN" "$CLI"
  R="$RUN/.claude/settings.json"
  check "settings add no branch rules for $BR" '! jq -e "(.permissions.allow[] | select(startswith(\"Bash(git switch run\") or . == \"Bash(git switch a b)\" or . == \"Bash(git switch a:b)\")) , (.permissions.deny[] | select(test(\"^Bash\\\\(git push\\\\*(run|a)\")))" "$R" >/dev/null'
done
# 0.5.0: --print, and a clear fallback when the file cannot be written (some sandboxes block it).
new_run_folder
run /dev/null bash -c 'cd "$1" && "$2" settings --print' _ "$RUN" "$CLI"
expect "settings --print writes JSON to stdout" 0 '"Bash(sf-adsd *)"'
check "settings --print writes no file" '[[ ! -e "$RUN/.claude/settings.json" ]]'
check "settings --print output is valid JSON" 'jq -e .permissions <<<"$OUT" >/dev/null'
new_run_folder
mkdir -p "$RUN/.claude" && chmod a-w "$RUN/.claude"
run /dev/null bash -c 'cd "$1" && "$2" settings' _ "$RUN" "$CLI"
expect "a settings file that cannot be written fails" 1 "Could not write .claude/settings.json"
expect "the failure names the full CLI path to run in a plain terminal" 1 "'$CLI' settings"
chmod u+w "$RUN/.claude"
