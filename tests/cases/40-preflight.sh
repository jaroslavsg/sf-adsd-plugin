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
    "api repos/acme/proj/branches/run/test --silent") ;;
    "repo view acme/empty --json isEmpty --jq .isEmpty") echo true ;;
    "repo view acme/nobranch --json isEmpty --jq .isEmpty") echo false ;;
    *) return 1 ;;
  esac
}
SH
export FAKE_GH_SCENARIO="$TMP/gh-ok.sh"
# The run folders in these tests push to a GitHub repo that has the integration branch run/test.
pf_folder() { new_run_folder; git -C "$RUN" remote add origin "${1:-https://github.com/acme/proj.git}"; git -C "$RUN" update-ref refs/remotes/origin/run/test HEAD; }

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
# Story branches are pushed to origin with pull requests into the integration branch: preflight checks both before the run.
pf_folder git@github.com:acme/proj.git
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight reads an ssh GitHub remote" 0 "PASS  git remote origin: acme/proj"
expect "preflight finds the integration branch on GitHub" 0 "PASS  GitHub integration branch run/test: acme/proj has run/test"
expect "preflight keeps run files out of git" 0 "PASS  run files: not in git"
expect "preflight passes a local branch equal to origin" 0 "PASS  local branch: run/test matches origin/run/test"

new_run_folder
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails without an origin remote" 1 "FAIL  git remote origin: none"

pf_folder https://gitlab.example.com/acme/proj.git
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails on a remote that is not GitHub" 1 "is not a github.com repo"

pf_folder https://github.com/acme/empty
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight names an empty GitHub repo" 1 "acme/empty is empty; push run/test before the run"

pf_folder https://github.com/acme/nobranch.git
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails when GitHub has no integration branch" 1 "FAIL  GitHub integration branch run/test: acme/nobranch has no run/test; push it before the run: git push -u origin run/test"

pf_folder
echo x > "$RUN/x.txt" && git -C "$RUN" add x.txt && git -C "$RUN" commit -qm "local only"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight counts local commits not on origin" 1 "has 1 commits not on origin/run/test"

pf_folder
git -C "$RUN" update-ref -d refs/remotes/origin/run/test
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight says to fetch when origin branch is unknown" 1 "origin/run/test not fetched; run: git fetch origin"

pf_folder
git -C "$RUN" switch -q -c other && git -C "$RUN" branch -q -D run/test
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails when the integration branch is not checked out locally" 1 "FAIL  local branch: run/test does not exist locally; run: git switch run/test" "matches origin"

pf_folder
git -C "$RUN" add -f sf-adsd.json && git -C "$RUN" commit -qm "oops"
git -C "$RUN" update-ref refs/remotes/origin/run/test HEAD
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "preflight fails when sf-adsd.json is committed" 1 "sf-adsd.json is committed"

pf_folder
mkdir -p "$RUN/.claude" && echo '{}' > "$RUN/.claude/settings.json"
git -C "$RUN" add .claude/settings.json && git -C "$RUN" commit -qm "own settings"
git -C "$RUN" update-ref refs/remotes/origin/run/test HEAD
echo '{"a":1}' > "$RUN/.claude/settings.json"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && "$2" preflight' _ "$RUN" "$CLI"
expect "a tracked, changed settings.json only warns" 0 "WARN  run files: .claude/settings.json is tracked and changed locally"
export FAKE_GH_SCENARIO=/dev/null

# Plain sf-adsd must be this CLI, not an older installed copy.
export FAKE_GH_SCENARIO="$TMP/gh-ok.sh"
OLDCLI="$TMP/old plugin/sf-adsd/0.2.0/scripts"; mkdir -p "$OLDCLI"; printf '#!/bin/sh\necho old\n' > "$OLDCLI/sf-adsd"; chmod +x "$OLDCLI/sf-adsd"
pf_folder
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && PATH="$3:$PATH" "$2" preflight' _ "$RUN" "$CLI" "$OLDCLI"
expect "an older sf-adsd first on PATH is a warning" 0 "WARN  sf-adsd on PATH: plain sf-adsd runs $OLDCLI/sf-adsd, not this CLI"
expect "the warning says to use the full path or remove the old plugin" 0 "full path (.sf-adsd/cli-path), or remove the old plugin"
run "$TMP/sf-ok.sh" bash -c 'cd "$1" && PATH="$3:$PATH" "$2" preflight' _ "$RUN" "$CLI" "$PLUGIN/scripts"
expect "this CLI first on PATH passes" 0 "PASS  sf-adsd on PATH: this CLI" "WARN  sf-adsd on PATH"
export FAKE_GH_SCENARIO=/dev/null
