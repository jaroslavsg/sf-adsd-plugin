# sf-adsd prs / pr-edits: the state of the run's story PRs and the hand edits made on them.

# prs_events <build|qa>: the latest `pr` event per branch, one JSON line each. A PR logged while the
# stage was the gate that follows the stage counts for that stage (build: build, gate3; qa: qa, gate4).
# Left out: stories with a `story_dropped` event, and every PR but the latest per branch prefix
# (feature/, fix/, docs/) and key (`story`: the story, bug or finding key), so a story rebuilt on
# `feature/<KEY>-2` or a fix redone on `fix/<key>-2` replaces the earlier PR. Sets PRS_LINES.
# When the log cannot be read, prints the jq error and exits 3 (never "no PRs").
prs_events() {
  local err="$LOG_DIR/.prs-err.$$"
  if ! PRS_LINES="$(jq -sc --arg a "$1" --arg b "$2" '
    [.[] | select(.type == "story_dropped") | .story] as $dropped
    | [.[] | select(.type == "pr" and (.stage == $a or .stage == $b))
        | select((.story // "") as $s | [$dropped[] | select(. == $s)] | length == 0)] as $prs
    | def group: (.story // "") as $k | (.branch // "") | capture("^(?<p>feature|fix|docs)/") | .p + " " + $k;
    (reduce ($prs[] | select(group)) as $e ({}; .[$e | group] = $e.branch)) as $latest
    | [$prs[] | select(([group] | length == 0) or .branch == $latest[group])]
    | reduce .[] as $e ({}; .[($e.branch // $e.url // "")] = $e) | .[]' "$LOG_DIR/run.jsonl" 2>"$err")"; then
    echo "sf-adsd: cannot read the run log: $(tr '\n' ' ' < "$err")" >&2; rm -f "$err"; exit 3
  fi
  rm -f "$err"
}

# prs_args <name> <stage>: sets PRS_A and PRS_B (the log stages to read) and PRS_GATE, or exits 2.
prs_args() {
  case "${2:-}" in
    build) PRS_A=build PRS_B=gate3 PRS_GATE=gate3 ;;
    qa) PRS_A=qa PRS_B=gate4 PRS_GATE=gate4 ;;
    *) echo "Usage: sf-adsd $1 <build|qa>" >&2; exit 2 ;;
  esac
}

prs_main() {
  prs_args prs "$@"
  require_run_folder
  local line story url info state rc=0
  [[ -f "$LOG_DIR/run.jsonl" ]] || return 0
  prs_events "$PRS_A" "$PRS_B"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    story="$(jq -r '.story // ""' <<<"$line")"; url="$(jq -r '.url // ""' <<<"$line")"
    if ! info="$(gh pr view "$url" --json state,mergeable,headRefOid 2>&1)"; then
      echo "UNKNOWN $story $url: $(tr '\n' ' ' <<<"$info" | sed 's/ *$//')"; rc=3; continue
    fi
    state="$(jq -r '.state // "UNKNOWN"' <<<"$info" 2>/dev/null)" || state=UNKNOWN
    if [[ "$(jq -r '.mergeable // ""' <<<"$info" 2>/dev/null)" == CONFLICTING ]]; then
      echo "$state $story $url (conflict)"
    else
      echo "$state $story $url"
    fi
    [[ "$state" == OPEN && "$rc" == 0 ]] && rc=1
  done <<<"$PRS_LINES"
  return "$rc"
}

pr_edits_main() {
  prs_args pr-edits "$@"
  require_run_folder; require_state
  local line story url head info state tip commits sha f n=0 m rc=0 files
  [[ -f "$LOG_DIR/run.jsonl" ]] || return 0
  prs_events "$PRS_A" "$PRS_B"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    story="$(jq -r '.story // ""' <<<"$line")"; url="$(jq -r '.url // ""' <<<"$line")"
    head="$(jq -r '.head_sha // ""' <<<"$line")"
    if ! info="$(gh pr view "$url" --json state,mergeable,headRefOid 2>&1)"; then
      echo "UNKNOWN $story $url: $(tr '\n' ' ' <<<"$info" | sed 's/ *$//')"; rc=3; continue
    fi
    state="$(jq -r '.state // ""' <<<"$info" 2>/dev/null)"
    [[ "$state" == MERGED ]] || continue
    jq -e --arg u "$url" 'select(.type == "pr_checked" and .url == $u)' "$LOG_DIR/run.jsonl" >/dev/null 2>&1 && continue
    tip="$(jq -r '.headRefOid // ""' <<<"$info")"
    if [[ -z "$head" || -z "$tip" ]] || ! commits="$(git -C "$RUN_DIR" rev-list --first-parent --no-merges "$head..$tip" 2>/dev/null)"; then
      echo "$url: commits not in the local repo; run git pull --ff-only first"
      [[ "$rc" == 3 ]] || rc=1; continue
    fi
    n=0; files=""
    while IFS= read -r sha; do
      [[ -n "$sha" ]] || continue
      n=$((n + 1))
      files="$files"$'\n'"$(git -C "$RUN_DIR" -c core.quotePath=false diff-tree --root --no-commit-id --name-only -r "$sha")"
    done <<<"$commits"
    files="$(grep -v '^$' <<<"$files" | sort -u || true)"
    m=0
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      jq -e --arg u "$url" --arg f "$f" 'select(.type == "hand_edit" and .pr == $u and .file == $f)' "$LOG_DIR/run.jsonl" >/dev/null 2>&1 && continue
      log_event hand_edit "$(jq -nc --arg f "$f" --arg s "$PRS_GATE" --arg u "$url" '{file: $f, in_stage: $s, pr: $u}')"
      m=$((m + 1))
    done <<<"$files"
    log_event pr_checked "$(jq -nc --arg u "$url" --argjson c "$n" '{url: $u, commits: $c}')"
    echo "$url: $n commits by hand, $m files"
  done <<<"$PRS_LINES"
  return "$rc"
}
