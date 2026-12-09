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
  if gh auth status >/dev/null 2>&1; then pf PASS "gh login" "logged in"; else pf FAIL "gh login" "not logged in; run: gh auth login"; fi
  if [[ $PF_FAILED == 0 ]]; then echo "Preflight PASSED"; else echo "Preflight FAILED"; exit 1; fi
}
