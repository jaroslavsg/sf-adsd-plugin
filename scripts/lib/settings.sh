# sf-adsd settings: writes the run folder's .claude/settings.json from the plugin's template and
# sf-adsd.json. An existing file is merged, never replaced: its own allow and deny rules stay.
# Salesforce CLI commands are allowed only with the run's own org aliases; any other org asks first.

settings_main() {
  require_run_folder
  local cfg="$RUN_DIR/sf-adsd.json" tpl="$SF_ADSD_HOME/templates/run-folder/settings.json"
  local out="$RUN_DIR/.claude/settings.json" existing='{}'
  jq -e 'type == "object"' "$cfg" >/dev/null 2>&1 || { echo "sf-adsd.json is not valid JSON" >&2; exit 2; }
  if [[ -f "$out" ]]; then
    existing="$(cat "$out")"
    jq -e 'type == "object"' <<<"$existing" >/dev/null 2>&1 || { echo ".claude/settings.json is not valid JSON; fix it first" >&2; exit 2; }
  fi
  mkdir -p "$RUN_DIR/.claude"
  jq -n --argjson cur "$existing" --slurpfile tpl "$tpl" --slurpfile cfg "$cfg" '
    def uniq: reduce .[] as $x ([]; if any(.[]; . == $x) then . else . + [$x] end);
    ($cfg[0] | [.orgAlias, .deployCheckOrgAlias] | map(select(type == "string" and . != "")) | uniq) as $aliases
    | [$aliases[] as $a | ("--target-org \($a)", "--target-org=\($a)", "-o \($a)") as $f
        | "Bash(sf * \($f))", "Bash(sf * \($f) *)"] as $sf
    | [$cfg[0].git.branch? | select(type == "string" and . != "" and (test("[*?\\[ :()]") | not))] as $br
    | [$br[] | "Bash(git switch \(.))"] as $sw
    | [$br[] | "Bash(git push*\(.)*)"] as $swdeny
    | ($cur * $tpl[0])
    | .permissions.allow = ((($cur.permissions.allow // []) + ($tpl[0].permissions.allow // []) + $sf + $sw) | uniq)
    | .permissions.deny = ((($cur.permissions.deny // []) + ($tpl[0].permissions.deny // []) + $swdeny) | uniq)' > "$out.tmp" \
    && mv "$out.tmp" "$out" || { rm -f "$out.tmp"; echo "Could not write .claude/settings.json" >&2; exit 1; }
  echo "Wrote .claude/settings.json (Salesforce CLI allowed on: $(jq -r '[.orgAlias, .deployCheckOrgAlias] | map(select(. != null and . != "")) | join(", ")' "$cfg"))"
}
