# sf-adsd preflight: checks a run folder before a run. Prints PASS/WARN/FAIL lines; exit 1 on any FAIL.
# Atlassian (Jira project, Confluence space) is checked by the setup stage through MCP, not here.

PF_FAILED=0
pf() { # pf <PASS|WARN|FAIL> <check> <detail>
  printf '%-4s  %s: %s\n' "$1" "$2" "$3"
  [[ "$1" == FAIL ]] && PF_FAILED=1
  return 0
}

preflight_main() {
  require_run_folder
  local cfg="$RUN_DIR/sf-adsd.json" tool key val branch alias edition tracker gitmode err tools keys
  if ! jq -e 'type == "object"' "$cfg" >/dev/null 2>&1; then
    pf FAIL "config sf-adsd.json is not valid JSON" "$cfg"
    echo "Preflight FAILED"; exit 1
  fi
  if ! err="$( { cfg_edition && cfg_tracker && cfg_git_mode; } 2>&1 >/dev/null)" || [[ -n "$err" ]]; then
    pf FAIL "edition" "$err"
    echo "Preflight FAILED"; exit 1
  fi
  edition="$(cfg_edition)"; tracker="$(cfg_tracker)"; gitmode="$(cfg_git_mode)"
  pf PASS "edition" "$edition, tracker $tracker, git.mode $gitmode"
  # What the edition needs: gh only for pull requests, Jira keys only for the Jira tracker, git writes only with code.
  tools="jq git sf"; [[ "$edition" != plan && "$gitmode" == pr ]] && tools="$tools gh"
  for tool in $tools; do
    if command -v "$tool" >/dev/null 2>&1; then pf PASS "tool $tool" "found"; else pf FAIL "tool $tool" "not installed"; fi
  done
  preflight_cli_on_path
  keys="orgAlias git.branch"; [[ "$tracker" == jira ]] && keys="orgAlias jira.site jira.projectKey git.branch"
  for key in $keys; do
    val="$(jq -r ".$key // empty" "$cfg")"
    if [[ -n "$val" ]]; then pf PASS "config $key" "$val"; else pf FAIL "config $key" "missing in sf-adsd.json"; fi
  done
  if [[ "$edition" == plan ]]; then
    preflight_git_writable WARN
  else
    branch="$(git -C "$RUN_DIR" branch --show-current 2>/dev/null)"
    val="$(jq -r '.git.branch // empty' "$cfg")"
    if [[ "$branch" == main || "$branch" == master ]]; then pf FAIL "git branch" "on $branch; runs never work on $branch"
    elif [[ -n "$val" && "$branch" != "$val" ]]; then pf FAIL "git branch" "on $branch, config says $val"
    else pf PASS "git branch" "$branch"; fi
    preflight_git_writable FAIL
  fi
  for key in orgAlias deployCheckOrgAlias; do
    alias="$(jq -r ".$key // empty" "$cfg")"
    if [[ -z "$alias" ]]; then
      [[ "$key" == deployCheckOrgAlias && "$edition" == full ]] && pf WARN "deploy-check org" "none set; the deploy check will use the run org and is not a clean-org check"
      continue
    fi
    preflight_org "$alias"
  done
  if [[ "$edition" == plan ]]; then
    pf SKIP "GitHub" "the plan edition writes no code: no branches, pushes or pull requests"
  elif [[ "$gitmode" == local ]]; then
    pf SKIP "GitHub" "git.mode local: story branches stay in this folder, nothing is pushed"
  else
    local gh_ok=false
    if gh auth status >/dev/null 2>&1; then pf PASS "gh login" "logged in"; gh_ok=true; else pf FAIL "gh login" "not logged in; run: gh auth login"; fi
    preflight_remote "$gh_ok"
    preflight_local_branch
  fi
  preflight_run_files
  if [[ $PF_FAILED == 0 ]]; then echo "Preflight PASSED"; else echo "Preflight FAILED"; exit 1; fi
}

# preflight_cli_on_path: plain `sf-adsd` must be this CLI, not an older installed copy first on PATH.
preflight_cli_on_path() {
  local cli="$SF_ADSD_HOME/scripts/sf-adsd" found real mine
  if ! found="$(command -v sf-adsd 2>/dev/null)" || [[ -z "$found" ]]; then
    pf PASS "sf-adsd on PATH" "not on PATH; call it by its full path (.sf-adsd/cli-path): $cli"
    return 0
  fi
  real="$(cd "$(dirname "$found")" 2>/dev/null && pwd -P)/$(basename "$found")"
  mine="$(cd "$(dirname "$cli")" && pwd -P)/sf-adsd"
  if [[ "$real" == "$mine" ]]; then
    pf PASS "sf-adsd on PATH" "this CLI"
  else
    pf WARN "sf-adsd on PATH" "plain sf-adsd runs $found, not this CLI ($cli). Call this CLI by its full path (.sf-adsd/cli-path), or remove the old plugin"
  fi
}

# preflight_org <alias>: the org answers. The JSON decides, not the exit code: sf can exit non-zero
# when it cannot write its own logs (a sandbox that hides ~/.sf) and still print a good answer.
preflight_org() {
  local alias="$1" out status
  out="$(sf org display --target-org "$alias" --json 2>/dev/null | sed -n '/^[[:space:]]*{/,$p')"
  status="$(jq -r 'if (.result | type) == "object"
      then (.result.connectedStatus // (if .result.id then "Connected" else "" end)) else "" end' <<<"$out" 2>/dev/null)"
  if [[ "$status" == Connected ]]; then
    pf PASS "org login $alias" "connected"
  elif [[ -n "$status" ]]; then
    pf FAIL "org login $alias" "$status; log in again: sf org login web --alias $alias"
  else
    pf FAIL "org login $alias" "$(jq -r '.message // "no answer from sf"' <<<"$out" 2>/dev/null || echo "no answer from sf") Log in: sf org login web --alias $alias"
  fi
}

# preflight_git_writable <FAIL|WARN>: the run creates story branches and commits, so the repo's git folder
# must be writable. Some sandboxes mount a shared folder's .git read-only: git then prints success and
# changes nothing. The plan edition writes no code, so there it is only a warning.
preflight_git_writable() {
  local level="${1:-FAIL}" gd url
  if ! gd="$(git -C "$RUN_DIR" rev-parse --absolute-git-dir 2>/dev/null)" || [[ -z "$gd" ]]; then
    pf "$level" "git writable" "this folder is not a git repository"; return 0
  fi
  if [[ -w "$gd" && -w "$gd/objects" && -w "$gd/refs/heads" ]]; then
    pf PASS "git writable" "$gd"; return 0
  fi
  url="$(git -C "$RUN_DIR" remote get-url origin 2>/dev/null)"
  pf "$level" "git writable" "$gd is read-only here, so the run cannot create branches or commits (git may still print success). Use a clone on a writable disk as the run folder: git clone ${url:-<repo url>} ~/work/$(basename "$RUN_DIR"), then open that folder in Claude Code and run /sf-adsd:setup there. See docs/sandbox.md in the plugin"
}

# github_slug <remote url>: prints owner/repo for a github.com URL (https, ssh or git@), else returns 1.
github_slug() {
  local url="$1" slug
  case "$url" in
    https://github.com/*|http://github.com/*) slug="${url#*://github.com/}" ;;
    git@github.com:*) slug="${url#git@github.com:}" ;;
    ssh://git@github.com/*) slug="${url#ssh://git@github.com/}" ;;
    *) return 1 ;;
  esac
  slug="${slug%/}"; slug="${slug%.git}"
  [[ "$slug" == */* ]] || return 1
  printf '%s\n' "$slug"
}

# preflight_remote <gh logged in: true|false>: the run works on the integration branch (git.branch) and opens
# pull requests into it, and never pushes it, so origin must exist, be a GitHub repo, and already have it.
preflight_remote() {
  local url slug b
  b="$(jq -r '.git.branch // empty' "$RUN_DIR/sf-adsd.json" 2>/dev/null)"
  if ! url="$(git -C "$RUN_DIR" remote get-url origin 2>/dev/null)" || [[ -z "$url" ]]; then
    pf FAIL "git remote origin" "none; the run cannot open pull requests. Create the GitHub repo, then: git remote add origin <url> and git push -u origin ${b:-<branch>}"
    return 0
  fi
  if ! slug="$(github_slug "$url")"; then
    pf FAIL "git remote origin" "$url is not a github.com repo; the run opens its pull requests with gh"
    return 0
  fi
  pf PASS "git remote origin" "$slug"
  [[ -n "$b" ]] || return 0
  [[ "$1" == true ]] || { pf FAIL "GitHub integration branch $b" "not checked: gh is not logged in"; return 0; }
  if gh api "repos/$slug/branches/$b" --silent >/dev/null 2>&1; then
    pf PASS "GitHub integration branch $b" "$slug has $b"
  elif [[ "$(gh repo view "$slug" --json isEmpty --jq .isEmpty 2>/dev/null)" == true ]]; then
    pf FAIL "GitHub integration branch $b" "$slug is empty; push $b before the run: git push -u origin $b"
  else
    pf FAIL "GitHub integration branch $b" "$slug has no $b; push it before the run: git push -u origin $b"
  fi
}

# preflight_local_branch: the integration branch must not be ahead of origin (the run never pushes it).
preflight_local_branch() {
  local b n
  b="$(jq -r '.git.branch // empty' "$RUN_DIR/sf-adsd.json" 2>/dev/null)"
  [[ -n "$b" ]] || return 0
  if ! git -C "$RUN_DIR" rev-parse --verify -q "refs/remotes/origin/$b" >/dev/null 2>&1; then
    pf FAIL "local branch" "origin/$b not fetched; run: git fetch origin"
    return 0
  fi
  if ! git -C "$RUN_DIR" rev-parse --verify -q "refs/heads/$b" >/dev/null 2>&1; then
    pf FAIL "local branch" "$b does not exist locally; run: git switch $b"
    return 0
  fi
  if ! n="$(git -C "$RUN_DIR" rev-list --count "refs/remotes/origin/$b..refs/heads/$b" 2>/dev/null)" || [[ -z "$n" ]]; then
    pf FAIL "local branch" "cannot compare $b with origin/$b"
  elif [[ "$n" != 0 ]]; then
    pf FAIL "local branch" "$b has $n commits not on origin/$b; push them or start from origin/$b"
  else
    pf PASS "local branch" "$b matches origin/$b"
  fi
}

# preflight_run_files: the run's own files stay out of git so they never travel into pull requests.
preflight_run_files() {
  local f bad=0
  for f in sf-adsd.json .mcp.json; do
    if [[ -n "$(git -C "$RUN_DIR" ls-files -- "$f" 2>/dev/null)" ]]; then
      pf FAIL "run files" "$f is committed; run files stay out of git: git rm --cached $f, commit, and let /sf-adsd:setup exclude it"
      bad=1
    fi
  done
  if [[ -n "$(git -C "$RUN_DIR" ls-files -- .sf-adsd 2>/dev/null)" ]]; then
    pf FAIL "run files" ".sf-adsd/ is committed; it is the run's local state and never goes into git: git rm -r --cached .sf-adsd, commit, and add .sf-adsd/ to .git/info/exclude"
    bad=1
  elif ! git -C "$RUN_DIR" check-ignore -q .sf-adsd/ 2>/dev/null; then
    pf WARN "run files" ".sf-adsd/ is not ignored; add the line .sf-adsd/ to .git/info/exclude (/sf-adsd:setup does this) so the run's state never goes into a commit"
  fi
  [[ $bad == 0 ]] && pf PASS "run files" "not in git"
  if [[ -n "$(git -C "$RUN_DIR" ls-files -- .claude/settings.json 2>/dev/null)" ]] \
     && ! git -C "$RUN_DIR" diff --quiet -- .claude/settings.json 2>/dev/null; then
    pf WARN "run files" ".claude/settings.json is tracked and changed locally; never commit it in a story"
  fi
  return 0
}
