# sf-adsd settings [--print]: writes the run folder's .claude/settings.json from the plugin's template and
# sf-adsd.json. An existing file is merged, never replaced: its own allow and deny rules stay.
# Salesforce CLI commands are allowed only with the run's own org aliases; any other org asks first.
# --print writes the merged settings to stdout instead of the file.

settings_main() {
  local print=false
  case "${1:-}" in
    --print) print=true ;;
    "") ;;
    *) echo "Usage: sf-adsd settings [--print]" >&2; exit 2 ;;
  esac
  require_run_folder
  local cfg="$RUN_DIR/sf-adsd.json" tpl="$SF_ADSD_HOME/templates/run-folder/settings.json"
  local out="$RUN_DIR/.claude/settings.json" existing='{}' merged
  jq -e 'type == "object"' "$cfg" >/dev/null 2>&1 || { echo "sf-adsd.json is not valid JSON" >&2; exit 2; }
  if [[ -f "$out" ]]; then
    existing="$(cat "$out")"
    jq -e 'type == "object"' <<<"$existing" >/dev/null 2>&1 || { echo ".claude/settings.json is not valid JSON; fix it first" >&2; exit 2; }
  fi
  merged="$(jq -n --argjson cur "$existing" --slurpfile tpl "$tpl" --slurpfile cfg "$cfg" '
    def uniq: reduce .[] as $x ([]; if any(.[]; . == $x) then . else . + [$x] end);
    ($cfg[0] | [.orgAlias, .deployCheckOrgAlias] | map(select(type == "string" and . != "")) | uniq) as $aliases
    | [$aliases[] as $a | ("--target-org \($a)", "--target-org=\($a)", "-o \($a)") as $f
        | "Bash(sf * \($f))", "Bash(sf * \($f) *)"] as $sf
    | [$cfg[0].git.branch? | select(type == "string" and . != "" and (test("[*?\\[ :()]") | not))] as $br
    | [$br[] | "Bash(git switch \(.))"] as $sw
    | [$br[] | "Bash(git push*\(.)*)"] as $swdeny
    | ($cur * $tpl[0])
    | .permissions.allow = ((($cur.permissions.allow // []) + ($tpl[0].permissions.allow // []) + $sf + $sw) | uniq)
    | .permissions.deny = ((($cur.permissions.deny // []) + ($tpl[0].permissions.deny // []) + $swdeny) | uniq)')" \
    || { echo "Could not build the settings" >&2; exit 1; }
  if [[ "$print" == true ]]; then printf '%s\n' "$merged"; return 0; fi
  if ! { mkdir -p "$RUN_DIR/.claude" && printf '%s\n' "$merged" > "$out.tmp" && mv "$out.tmp" "$out"; } 2>/dev/null; then
    rm -f "$out.tmp" 2>/dev/null
    echo "Could not write .claude/settings.json (Claude Code, or the sandbox it runs in, may not write this file)." >&2
    echo "Run this in a plain terminal (in a sandbox: a shell inside the sandbox, not Claude Code), in $RUN_DIR:" >&2
    printf "  '%s' settings\n" "$SF_ADSD_HOME/scripts/sf-adsd" >&2
    exit 1
  fi
  echo "Wrote .claude/settings.json (Salesforce CLI allowed on: $(jq -r '[.orgAlias, .deployCheckOrgAlias] | map(select(. != null and . != "")) | join(", ")' "$cfg"))"
}
