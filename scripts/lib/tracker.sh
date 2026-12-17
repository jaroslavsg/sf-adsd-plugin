# The files tracker (tracker: files in sf-adsd.json): epics, stories and bugs in .sf-adsd/tracker/items.json,
# pages in .sf-adsd/tracker/pages/<name>.md. It stands in for Jira and Confluence; skills/deliver/tracker-files.md
# maps each Jira and Confluence action to these commands. Text (a body, a comment, a page) comes on stdin.
#
#   sf-adsd item add <epic|story|bug> [--parent KEY] [--label L]... <summary>   prints the new key
#   sf-adsd item get <KEY>                                                       the item as Markdown
#   sf-adsd item list [--type T] [--parent KEY] [--label L] [--status S]          KEY  type  status  summary
#   sf-adsd item status <KEY> <status>
#   sf-adsd item comment <KEY>
#   sf-adsd item update <KEY> [--summary S]                                      a body on stdin replaces the body
#   sf-adsd item export <dir>                                                    items, pages and an index as Markdown
#   sf-adsd page <put|get> <name> | page list

tracker_init() {
  require_run_folder
  TRACKER_DIR="$RUN_DIR/.sf-adsd/tracker"
  ITEMS="$TRACKER_DIR/items.json"
  ensure_state_dir
  mkdir -p "$TRACKER_DIR/pages"
  [[ -f "$ITEMS" ]] || echo '{"next":1,"items":[]}' > "$ITEMS"
}

# tracker_stdin: the text on stdin, or nothing when stdin is a terminal.
tracker_stdin() { if [[ ! -t 0 ]]; then cat; fi; }

tracker_need() { # tracker_need <key>: exits 1 when there is no such item
  jq -e --arg k "$1" 'any(.items[]; .key == $k)' "$ITEMS" >/dev/null || { echo "sf-adsd: no item $1" >&2; exit 1; }
}

item_markdown() { # item_markdown <key>
  jq -r --arg k "$1" '.items[] | select(.key == $k)
    | "# \(.key): \(.summary)\n\ntype: \(.type) · status: \(.status)"
      + (if .parent then " · parent: \(.parent)" else "" end)
      + (if (.labels | length) > 0 then " · labels: \(.labels | join(", "))" else "" end)
      + (if .body != "" then "\n\n\(.body)" else "" end)
      + (if (.comments | length) > 0 then "\n\n## Comments\n" + ([.comments[] | "\n- \(.ts): \(.text)"] | join("")) else "" end)' "$ITEMS"
}

item_main() {
  tracker_init
  local sub="${1:-}"; shift || true
  local type="" parent="" labels='[]' status="" summary="" key prefix text dir k
  case "$sub" in
    add)
      type="${1:-}"; shift || true
      case "$type" in epic|story|bug) ;; *) echo "Usage: sf-adsd item add <epic, story or bug> [--parent KEY] [--label L]... <summary>" >&2; exit 2 ;; esac
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --parent) parent="${2:-}"; shift 2 ;;
          --label) labels="$(jq -c --arg l "${2:-}" '. + [$l]' <<<"$labels")"; shift 2 ;;
          *) summary="${summary:+$summary }$1"; shift ;;
        esac
      done
      [[ -n "$summary" ]] || { echo "sf-adsd: item add needs a summary" >&2; exit 2; }
      [[ -z "$parent" ]] || tracker_need "$parent"
      text="$(tracker_stdin)"
      prefix="$(cfg_get .jira.projectKey RUN)"
      key="$prefix-$(jq -r '.next' "$ITEMS")"
      json_update "$ITEMS" '.next += 1 | .items += [{key: $k, type: $ty, summary: $s, body: $b, status: "To Do",
          parent: (if $p == "" then null else $p end), labels: $l, comments: [], created: $t, updated: $t}]' \
        --arg k "$key" --arg ty "$type" --arg s "$summary" --arg b "$text" --arg p "$parent" --argjson l "$labels" --arg t "$(now_utc)"
      echo "$key" ;;
    get)
      [[ -n "${1:-}" ]] || { echo "Usage: sf-adsd item get <KEY>" >&2; exit 2; }
      tracker_need "$1"; item_markdown "$1" ;;
    list)
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --type) type="${2:-}"; shift 2 ;;
          --parent) parent="${2:-}"; shift 2 ;;
          --label) labels="${2:-}"; shift 2 ;;
          --status) status="${2:-}"; shift 2 ;;
          *) echo "Usage: sf-adsd item list [--type T] [--parent KEY] [--label L] [--status S]" >&2; exit 2 ;;
        esac
      done
      [[ "$labels" == '[]' ]] && labels=""
      jq -r --arg ty "$type" --arg p "$parent" --arg l "$labels" --arg st "$status" '.items[]
        | select(($ty == "" or .type == $ty) and ($p == "" or .parent == $p) and ($l == "" or any(.labels[]; . == $l)) and ($st == "" or .status == $st))
        | "\(.key)  \(.type)  \(.status)  \(.summary)"' "$ITEMS" ;;
    status)
      key="${1:-}"; shift || true; status="$*"
      [[ -n "$key" && -n "$status" ]] || { echo "Usage: sf-adsd item status <KEY> <status>" >&2; exit 2; }
      tracker_need "$key"
      json_update "$ITEMS" '(.items[] | select(.key == $k)) |= (.status = $s | .updated = $t)' --arg k "$key" --arg s "$status" --arg t "$(now_utc)"
      echo "$key: $status" ;;
    comment)
      key="${1:-}"; [[ -n "$key" ]] || { echo "Usage: sf-adsd item comment <KEY>   (text on stdin)" >&2; exit 2; }
      tracker_need "$key"; text="$(tracker_stdin)"
      [[ -n "$text" ]] || { echo "sf-adsd: no comment text on stdin" >&2; exit 2; }
      json_update "$ITEMS" '(.items[] | select(.key == $k)) |= (.comments += [{ts: $t, text: $x}] | .updated = $t)' \
        --arg k "$key" --arg x "$text" --arg t "$(now_utc)"
      echo "$key: comment added" ;;
    update)
      key="${1:-}"; shift || true
      [[ -n "$key" ]] || { echo "Usage: sf-adsd item update <KEY> [--summary S]   (a new body on stdin)" >&2; exit 2; }
      tracker_need "$key"
      while [[ $# -gt 0 ]]; do
        case "$1" in --summary) summary="${2:-}"; shift 2 ;; *) echo "Unknown option: $1" >&2; exit 2 ;; esac
      done
      text="$(tracker_stdin)"
      json_update "$ITEMS" '(.items[] | select(.key == $k)) |= ((if $s != "" then .summary = $s else . end)
          | (if $b != "" then .body = $b else . end) | .updated = $t)' \
        --arg k "$key" --arg s "$summary" --arg b "$text" --arg t "$(now_utc)"
      echo "$key: updated" ;;
    export)
      dir="${1:-}"; [[ -n "$dir" ]] || { echo "Usage: sf-adsd item export <dir>" >&2; exit 2; }
      mkdir -p "$dir/pages"
      { echo "# Run items"; echo
        jq -r '.items[] | "- [\(.key)](\(.key).md) \(.type), \(.status): \(.summary)"' "$ITEMS"
        if ls "$TRACKER_DIR/pages/"*.md >/dev/null 2>&1; then
          echo; echo "## Pages"; echo
          for k in "$TRACKER_DIR/pages/"*.md; do echo "- [$(basename "$k" .md)](pages/$(basename "$k"))"; done
        fi; } > "$dir/README.md"
      for k in $(jq -r '.items[].key' "$ITEMS"); do item_markdown "$k" > "$dir/$k.md"; done
      for k in "$TRACKER_DIR/pages/"*.md; do [[ -e "$k" ]] && cp "$k" "$dir/pages/"; done
      echo "Exported $(jq '.items | length' "$ITEMS") items to $dir" ;;
    *) awk '/^#   sf-adsd item/ { sub(/^# +/, ""); print }' "$SF_ADSD_HOME/scripts/lib/tracker.sh" >&2; exit 2 ;;
  esac
}

page_main() {
  tracker_init
  local sub="${1:-}" name="${2:-}" f
  case "$sub" in
    list) for f in "$TRACKER_DIR/pages/"*.md; do [[ -e "$f" ]] && basename "$f" .md; done; return 0 ;;
    put|get) ;;
    *) echo "Usage: sf-adsd page <put|get> <name> | sf-adsd page list" >&2; exit 2 ;;
  esac
  case "$name" in
    ""|*[!A-Za-z0-9._-]*|.*) echo "sf-adsd: a page name is letters, digits, '.', '_' and '-' (not starting with '.')" >&2; exit 2 ;;
  esac
  f="$TRACKER_DIR/pages/$name.md"
  if [[ "$sub" == put ]]; then
    tracker_stdin > "$f.tmp" && mv "$f.tmp" "$f"
    echo "Saved page $name (.sf-adsd/tracker/pages/$name.md)"
  else
    [[ -f "$f" ]] || { echo "sf-adsd: no page $name" >&2; exit 1; }
    cat "$f"
  fi
}
