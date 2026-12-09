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
  local cfg="$RUN_DIR/sf-adsd.json" tool key val branch alias out
  for tool in jq git sf gh; do
    if command -v "$tool" >/dev/null 2>&1; then pf PASS "tool $tool" "found"; else pf FAIL "tool $tool" "not installed"; fi
  done
  if ! jq -e 'type == "object"' "$cfg" >/dev/null 2>&1; then
    pf FAIL "config sf-adsd.json is not valid JSON" "$cfg"
    echo "Preflight FAILED"; exit 1
  fi
  for key in orgAlias jira.site jira.projectKey confluence.spaceKey git.branch; do
    val="$(jq -r ".$key // empty" "$cfg")"
    if [[ -n "$val" ]]; then pf PASS "config $key" "$val"; else pf FAIL "config $key" "missing in sf-adsd.json"; fi
  done
  branch="$(git -C "$RUN_DIR" branch --show-current 2>/dev/null)"
  val="$(jq -r '.git.branch // empty' "$cfg")"
  if [[ "$branch" == main || "$branch" == master ]]; then pf FAIL "git branch" "on $branch; runs never work on $branch"
  elif [[ -n "$val" && "$branch" != "$val" ]]; then pf FAIL "git branch" "on $branch, config says $val"
  else pf PASS "git branch" "$branch"; fi
  for key in orgAlias deployCheckOrgAlias; do
    alias="$(jq -r ".$key // empty" "$cfg")"
    if [[ -z "$alias" ]]; then
      [[ "$key" == deployCheckOrgAlias ]] && pf WARN "deploy-check org" "none set; the deploy check will use the run org and is not a clean-org check"
      continue
    fi
    if out="$(sf org display --target-org "$alias" --json 2>/dev/null)"; then pf PASS "org login $alias" "connected"
    else pf FAIL "org login $alias" "$(jq -r '.message // "no answer from sf"' <<<"$out" 2>/dev/null) Log in: sf org login web --alias $alias"; fi
  done
  local gh_ok=false
  if gh auth status >/dev/null 2>&1; then pf PASS "gh login" "logged in"; gh_ok=true; else pf FAIL "gh login" "not logged in; run: gh auth login"; fi
  preflight_remote "$gh_ok"
  if [[ $PF_FAILED == 0 ]]; then echo "Preflight PASSED"; else echo "Preflight FAILED"; exit 1; fi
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

# preflight_remote <gh logged in: true|false>: the release pushes the run branch to origin and opens a
# pull request into main, so origin must exist, be a GitHub repo, and already have main.
preflight_remote() {
  local url slug
  if ! url="$(git -C "$RUN_DIR" remote get-url origin 2>/dev/null)" || [[ -z "$url" ]]; then
    pf FAIL "git remote origin" "none; the release cannot push. Create the GitHub repo, then: git remote add origin <url> and git push -u origin main"
    return 0
  fi
  if ! slug="$(github_slug "$url")"; then
    pf FAIL "git remote origin" "$url is not a github.com repo; the release opens its pull request with gh"
    return 0
  fi
  pf PASS "git remote origin" "$slug"
  [[ "$1" == true ]] || { pf FAIL "GitHub base branch main" "not checked: gh is not logged in"; return 0; }
  if gh api "repos/$slug/branches/main" --silent >/dev/null 2>&1; then
    pf PASS "GitHub base branch main" "$slug has main"
  elif [[ "$(gh repo view "$slug" --json isEmpty --jq .isEmpty 2>/dev/null)" == true ]]; then
    pf FAIL "GitHub base branch main" "$slug is empty; push main before the run: git push -u origin main"
  else
    pf FAIL "GitHub base branch main" "$slug has no main branch, or gh cannot read the repo; the pull request goes into main. Push it: git push -u origin main"
  fi
}
