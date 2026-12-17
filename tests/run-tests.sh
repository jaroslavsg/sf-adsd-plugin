#!/usr/bin/env bash
# Tests for scripts/sf-adsd. sf and gh are replaced by tests/fake-bin, so no org or GitHub is contacted.
# Each file in tests/cases/ is one section; they run in name order.
#
# Usage: tests/run-tests.sh [<section-name-glob>]
set -uo pipefail
PLUGIN="$(cd "$(dirname "$0")/.." && pwd)"
CLI="$PLUGIN/scripts/sf-adsd"
FIXTURES="$PLUGIN/tests/fixtures"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/sf-adsd-tests.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT
export PATH="$PLUGIN/tests/fake-bin:$PATH" FAKE_SF_LOG="$TMP/sf.log" FAKE_GH_LOG="$TMP/gh.log" FAKE_CURL_LOG="$TMP/curl.log"
export FAKE_SF_SCENARIO=/dev/null FAKE_GH_SCENARIO=/dev/null FAKE_CURL_SCENARIO=/dev/null
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com

PASSED=0 FAILED=0
pass() { echo "PASS  $1"; PASSED=$((PASSED + 1)); }
failed() { echo "FAIL  $1"; echo "$2" | sed 's/^/      /'; FAILED=$((FAILED + 1)); }

# run <sf-scenario-file> <command...>: runs the command, keeps exit code in RC and output in OUT.
run() {
  local scenario="$1"; shift
  : > "$FAKE_SF_LOG"; : > "$FAKE_GH_LOG"; : > "$FAKE_CURL_LOG"
  export FAKE_SF_SCENARIO="$scenario"
  OUT="$("$@" 2>&1)"; RC=$?
}
expect() { # expect <name> <expected-rc> <text that must be in OUT> [<text that must not be in OUT>]
  if [[ "$RC" != "$2" ]]; then failed "$1" "exit $RC, expected $2. Output:"$'\n'"$OUT"; return; fi
  if ! grep -qF -- "$3" <<<"$OUT"; then failed "$1" "missing: $3. Output:"$'\n'"$OUT"; return; fi
  if [[ -n "${4:-}" ]] && grep -qF -- "$4" <<<"$OUT"; then failed "$1" "unexpected: $4. Output:"$'\n'"$OUT"; return; fi
  pass "$1"
}
check() { # check <name> <shell condition...>: passes when the condition holds
  local name="$1"; shift
  if eval "$*"; then pass "$name"; else failed "$name" "condition failed: $*"; fi
}

# new_run_folder: a fresh run folder (path with spaces) holding a git repo on run/test and a valid sf-adsd.json (kept out of git via .git/info/exclude).
# Sets RUN to its path.
new_run_folder() {
  RUN="$TMP/run folder with spaces"
  rm -rf "$RUN"; mkdir -p "$RUN/force-app/main/default/classes"
  cat > "$RUN/sf-adsd.json" <<'JSON'
{"orgAlias":"practice-org","deployCheckOrgAlias":"practice-check","jira":{"site":"example.atlassian.net","projectKey":"PRAC"},"git":{"branch":"run/test"}}
JSON
  git -C "$RUN" init -q -b run/test
  printf '%s\n' "sf-adsd.json" ".mcp.json" ".sf-adsd/" >> "$RUN/.git/info/exclude"
  echo "# project" > "$RUN/README.md"
  git -C "$RUN" add README.md && git -C "$RUN" commit -qm "Initial"
}

for section in "$PLUGIN"/tests/cases/${1:-*}.sh; do
  [[ -e "$section" ]] || continue
  echo "--- $(basename "$section" .sh)"
  # shellcheck source=/dev/null
  source "$section"
done

echo "$PASSED passed, $FAILED failed"
[[ $FAILED == 0 ]]
