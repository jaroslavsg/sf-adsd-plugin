# Run configuration from sf-adsd.json: the edition (which stages run), the tracker and the git mode.
#   edition   full (default) | build | plan
#   tracker   jira (default) | files
#   git.mode  pr (default)   | local

# cfg_get <jq path> <default>: a value from sf-adsd.json in RUN_DIR, or the default when missing or empty.
cfg_get() {
  local v
  v="$(jq -r "$1 // empty" "$RUN_DIR/sf-adsd.json" 2>/dev/null)"
  printf '%s\n' "${v:-$2}"
}

# cfg_edition / cfg_tracker / cfg_git_mode: the value, checked; exit 2 on an unknown one.
cfg_edition() {
  local v; v="$(cfg_get .edition full)"
  case "$v" in full|build|plan) printf '%s\n' "$v" ;; *) echo "sf-adsd.json: edition must be full, build or plan (is: $v)" >&2; exit 2 ;; esac
}
cfg_tracker() {
  local v; v="$(cfg_get .tracker jira)"
  case "$v" in jira|files) printf '%s\n' "$v" ;; *) echo "sf-adsd.json: tracker must be jira or files (is: $v)" >&2; exit 2 ;; esac
}
cfg_git_mode() {
  local v; v="$(cfg_get .git.mode pr)"
  case "$v" in pr|local) printf '%s\n' "$v" ;; *) echo "sf-adsd.json: git.mode must be pr or local (is: $v)" >&2; exit 2 ;; esac
}

# edition_stages: the stages of the run folder's edition, in order, space-separated.
edition_stages() {
  local e; e="$(cfg_edition)" || return 2
  case "$e" in
    full) echo "setup refine gate1 design gate2 build gate3 qa gate4 release gate5 done" ;;
    build) echo "setup intake design gate2 build gate3 qa gate4 done" ;;
    plan) echo "setup refine gate1 design gate2 done" ;;
  esac
}

# sf-adsd edition: the three settings, one per line ("edition full", "tracker jira", "git.mode pr").
edition_main() {
  require_run_folder
  local e t g
  e="$(cfg_edition)" || exit 2; t="$(cfg_tracker)" || exit 2; g="$(cfg_git_mode)" || exit 2
  printf 'edition %s\ntracker %s\ngit.mode %s\n' "$e" "$t" "$g"
}

# sf-adsd stages                 the edition's stages, one per line; a gate as "gate3 2/3" (its place among the gates)
# sf-adsd stages next <stage>    the stage after <stage>
# sf-adsd stages gate <N>        "<place> of <count>" for gate N (1 to 5, the full edition's numbering)
stages_main() {
  require_run_folder
  local list st n=0 total=0 i=0 prev=""
  list="$(edition_stages)" || exit 2
  for st in $list; do case "$st" in gate?) total=$((total + 1)) ;; esac; done
  case "${1:-}" in
    "")
      for st in $list; do
        case "$st" in gate?) n=$((n + 1)); echo "$st $n/$total" ;; *) echo "$st" ;; esac
      done ;;
    next)
      [[ -n "${2:-}" ]] || { echo "Usage: sf-adsd stages next <stage>" >&2; exit 2; }
      for st in $list; do
        [[ "$prev" == "$2" ]] && { echo "$st"; return 0; }
        prev="$st"
      done
      echo "sf-adsd: $2 is not a stage of the $(cfg_edition) edition, or has none after it" >&2; exit 1 ;;
    gate)
      case "${2:-}" in 1|2|3|4|5) ;; *) echo "Usage: sf-adsd stages gate <1-5>" >&2; exit 2 ;; esac
      for st in $list; do
        case "$st" in gate?) i=$((i + 1)); [[ "$st" == "gate$2" ]] && { echo "$i of $total"; return 0; } ;; esac
      done
      echo "sf-adsd: gate $2 is not in the $(cfg_edition) edition" >&2; exit 1 ;;
    *) echo "Usage: sf-adsd stages [next <stage> | gate <N>]" >&2; exit 2 ;;
  esac
}
