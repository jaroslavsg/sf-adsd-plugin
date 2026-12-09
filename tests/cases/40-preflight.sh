# Preflight: checks before a run.
cat > "$TMP/sf-ok.sh" <<'SH'
respond() {
  case "$*" in
    "org display --target-org practice-org --json"|"org display --target-org practice-check --json")
      echo '{"status":0,"result":{"id":"00D000000000001","connectedStatus":"Connected"}}' ;;
    *) echo '{"status":1,"message":"No authorization information found for '"$4"'."}'; return 1 ;;
  esac
}
SH
cat > "$TMP/gh-ok.sh" <<'SH'
respond() { case "$*" in "auth status") echo "Logged in" ;; *) return 1 ;; esac; }
SH
export FAKE_GH_SCENARIO="$TMP/gh-ok.sh"

new_run_folder
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight passes on a good run folder" 0 "PASS  org login practice-org:" "FAIL"
expect "preflight checks the deploy-check org" 0 "PASS  org login practice-check:"
expect "preflight checks the branch" 0 "PASS  git branch:"
expect "preflight checks gh" 0 "PASS  gh login:"

git -C "$RUN" switch -q -c main
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails on main" 1 "FAIL  git branch:"

new_run_folder
jq '.orgAlias = "gone-org"' "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight names an org it cannot reach" 1 "FAIL  org login gone-org:"

new_run_folder
jq '.deployCheckOrgAlias = ""' "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "no deploy-check org is a warning" 0 "WARN  deploy-check org:"
expect "the warning says what it means" 0 "not a clean-org check"

new_run_folder
jq 'del(.jira.projectKey)' "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "a missing config value fails" 1 "FAIL  config jira.projectKey:"

new_run_folder
echo "not json" > "$RUN/sf-adsd.json"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "a broken config fails clearly" 1 "FAIL  config sf-adsd.json is not valid JSON"
export FAKE_GH_SCENARIO=/dev/null
