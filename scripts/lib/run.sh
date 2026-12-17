# Shared helpers: finding the run folder, time stamps and appending JSON lines.

# run_folder [<start-dir>]: prints the nearest folder at or above <start-dir> (default: the current
# folder) that holds sf-adsd.json. Returns 1 when there is none.
run_folder() {
  local dir
  dir="$(cd "${1:-$PWD}" 2>/dev/null && pwd -P)" || return 1
  while :; do
    [[ -f "$dir/sf-adsd.json" ]] && { printf '%s\n' "$dir"; return 0; }
    [[ "$dir" == "/" ]] && return 1
    dir="$(dirname "$dir")"
  done
}

# require_run_folder: sets RUN_DIR, STATE_FILE and LOG_DIR, or exits 3.
require_run_folder() {
  RUN_DIR="$(run_folder)" || { echo "sf-adsd: not in an sf-adsd run folder (no sf-adsd.json here or above)" >&2; exit 3; }
  STATE_FILE="$RUN_DIR/.sf-adsd/state.json"
  LOG_DIR="$RUN_DIR/.sf-adsd/log"
}

now_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# append_jsonl <file> <json>: appends the JSON value as one compact line.
append_jsonl() {
  mkdir -p "$(dirname "$1")"
  jq -c . <<<"$2" >> "$1"
}

# json_update <file> <jq-filter> [jq args...]: rewrites a JSON file through a jq filter, atomically.
json_update() {
  local file="$1" filter="$2"; shift 2
  local tmp="$file.tmp.$$"
  jq "$@" "$filter" "$file" > "$tmp" && mv "$tmp" "$file"
}

plugin_version() { jq -r '.version // "unknown"' "$SF_ADSD_HOME/.claude-plugin/plugin.json" 2>/dev/null || echo unknown; }

# ensure_state_dir: creates .sf-adsd/log in RUN_DIR and keeps .sf-adsd/ out of git.
ensure_state_dir() {
  mkdir -p "$RUN_DIR/.sf-adsd/log"
  # A read-only .git (some sandboxes) is left alone: preflight reports it.
  if [[ -d "$RUN_DIR/.git" ]] && ! grep -qx '.sf-adsd/' "$RUN_DIR/.git/info/exclude" 2>/dev/null; then
    { mkdir -p "$RUN_DIR/.git/info" && echo '.sf-adsd/' >> "$RUN_DIR/.git/info/exclude"; } 2>/dev/null || true
  fi
}
