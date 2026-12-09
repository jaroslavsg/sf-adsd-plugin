# Preflight: checks before a run.
cat > "$TMP/sf-ok.sh" <<'SH'
respond() {
  case "$*" in
    "org display --target-org practice-org --json"|"org display --target-org practice-check --json")
      echo '{"status":0,"result":{"id":"fake-org-id","connectedStatus":"Connected"}}' ;;
    *) echo '{"status":1,"message":"No authorization information found for '"$4"'."}'; return 1 ;;
  esac
}
SH
cat > "$TMP/gh-ok.sh" <<'SH'
respond() {
  case "$*" in
    "auth status") echo "Logged in" ;;
    "api repos/acme/proj/branches/main --silent") ;;
    "repo view acme/empty --json isEmpty --jq .isEmpty") echo true ;;
    "repo view acme/nomain --json isEmpty --jq .isEmpty") echo false ;;
    *) return 1 ;;
  esac
}
SH
export FAKE_GH_SCENARIO="$TMP/gh-ok.sh"
# The run folders in these tests push to a GitHub repo that has main.
pf_folder() { new_run_folder; git -C "$RUN" remote add origin "${1:-https://github.com/acme/proj.git}"; }

pf_folder
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight passes on a good run folder" 0 "PASS  org login practice-org:" "FAIL"
expect "preflight checks the deploy-check org" 0 "PASS  org login practice-check:"
expect "preflight checks the branch" 0 "PASS  git branch:"
expect "preflight checks gh" 0 "PASS  gh login:"

git -C "$RUN" switch -q -c main
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails on main" 1 "FAIL  git branch:"

pf_folder
jq '.orgAlias = "gone-org"' "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight names an org it cannot reach" 1 "FAIL  org login gone-org:"

pf_folder
jq '.deployCheckOrgAlias = ""' "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "no deploy-check org is a warning" 0 "WARN  deploy-check org:"
expect "the warning says what it means" 0 "not a clean-org check"

pf_folder
jq 'del(.jira.projectKey)' "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "a missing config value fails" 1 "FAIL  config jira.projectKey:"

pf_folder
echo "not json" > "$RUN/sf-adsd.json"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "a broken config fails clearly" 1 "FAIL  config sf-adsd.json is not valid JSON"
# The release pushes to origin and opens a pull request into main: preflight checks both before the run.
pf_folder git@github.com:acme/proj.git
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight reads an ssh GitHub remote" 0 "PASS  git remote origin: acme/proj"
expect "preflight finds main on GitHub" 0 "PASS  GitHub base branch main:"

new_run_folder
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails without an origin remote" 1 "FAIL  git remote origin: none"

pf_folder https://gitlab.example.com/acme/proj.git
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails on a remote that is not GitHub" 1 "is not a github.com repo"

pf_folder https://github.com/acme/empty
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight names an empty GitHub repo" 1 "acme/empty is empty; push main before the run"

pf_folder https://github.com/acme/nomain.git
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails when GitHub has no main" 1 "acme/nomain has no main branch"
export FAKE_GH_SCENARIO=/dev/null
