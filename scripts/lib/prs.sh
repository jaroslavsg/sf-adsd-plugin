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

# pr_lookup <pr event line>: sets PR_STATE (OPEN, MERGED, CLOSED), PR_CONFLICT (true/false) and PR_TIP (the
# branch's head). A GitHub PR is asked from gh; a local branch (url local:<branch>, git.mode local) is read
# from git: MERGED when its head is in the integration branch, OPEN while the branch exists, CLOSED when it
# was deleted unmerged. Returns 1 with PR_ERR set when gh cannot answer.
pr_lookup() {
  local line="$1" url branch head integ info
  url="$(jq -r '.url // ""' <<<"$line")"; PR_CONFLICT=false; PR_ERR=""
  case "$url" in
    local:*)
      branch="${url#local:}"; head="$(jq -r '.head_sha // ""' <<<"$line")"
      integ="$(jq -r '.git.branch // empty' "$RUN_DIR/sf-adsd.json" 2>/dev/null)"
      if PR_TIP="$(git -C "$RUN_DIR" rev-parse -q --verify "refs/heads/$branch" 2>/dev/null)"; then :; else PR_TIP="$head"; fi
      if [[ -n "$PR_TIP" ]] && git -C "$RUN_DIR" merge-base --is-ancestor "$PR_TIP" "refs/heads/$integ" 2>/dev/null; then
        PR_STATE=MERGED
      elif git -C "$RUN_DIR" rev-parse -q --verify "refs/heads/$branch" >/dev/null 2>&1; then
        PR_STATE=OPEN
      else
        PR_STATE=CLOSED
      fi
      return 0 ;;
  esac
  if ! info="$(gh pr view "$url" --json state,mergeable,headRefOid 2>&1)"; then
    PR_ERR="$(tr '\n' ' ' <<<"$info" | sed 's/ *$//')"; return 1
  fi
  PR_STATE="$(jq -r '.state // "UNKNOWN"' <<<"$info" 2>/dev/null)" || PR_STATE=UNKNOWN
  [[ "$(jq -r '.mergeable // ""' <<<"$info" 2>/dev/null)" == CONFLICTING ]] && PR_CONFLICT=true
  PR_TIP="$(jq -r '.headRefOid // ""' <<<"$info" 2>/dev/null)"
  return 0
}

prs_main() {
  prs_args prs "$@"
  require_run_folder
  local line story url state rc=0
  [[ -f "$LOG_DIR/run.jsonl" ]] || return 0
  prs_events "$PRS_A" "$PRS_B"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    story="$(jq -r '.story // ""' <<<"$line")"; url="$(jq -r '.url // ""' <<<"$line")"
    if ! pr_lookup "$line"; then
      echo "UNKNOWN $story $url: $PR_ERR"; rc=3; continue
    fi
    state="$PR_STATE"
    if [[ "$PR_CONFLICT" == true ]]; then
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
  local line story url head state tip commits sha f n=0 m rc=0 files
  [[ -f "$LOG_DIR/run.jsonl" ]] || return 0
  prs_events "$PRS_A" "$PRS_B"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    story="$(jq -r '.story // ""' <<<"$line")"; url="$(jq -r '.url // ""' <<<"$line")"
    head="$(jq -r '.head_sha // ""' <<<"$line")"
    if ! pr_lookup "$line"; then
      echo "UNKNOWN $story $url: $PR_ERR"; rc=3; continue
    fi
    state="$PR_STATE"
    [[ "$state" == MERGED ]] || continue
    jq -e --arg u "$url" 'select(.type == "pr_checked" and .url == $u)' "$LOG_DIR/run.jsonl" >/dev/null 2>&1 && continue
    tip="$PR_TIP"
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

# story_done_main <key> <branch> <base> <title>, the pull request body on stdin: after a story (or a
# fix or the docs) is committed, checks the branch, pushes it (never forced), opens its pull request
# into the integration branch or reuses the open one (the push updated it), logs the `pr` event and
# prints the PR's URL last. Exit 2: refused (branch name, no commit, files left); exit 4: push or gh failed.
story_done_main() {
  local key="${1:-}" branch="${2:-}" base="${3:-}" title="${4:-}" integ subject dirty out url sha how
  if [[ $# -ne 4 || -z "$key" || -z "$branch" || -z "$base" || -z "$title" ]]; then
    echo "Usage: sf-adsd story-done <key> <branch> <base> <title>   (pull request body on stdin)" >&2; exit 2
  fi
  require_run_folder; require_state
  integ="$(jq -r '.git.branch // empty' "$RUN_DIR/sf-adsd.json" 2>/dev/null)"
  [[ -n "$integ" ]] || { echo "sf-adsd: git.branch is missing in sf-adsd.json" >&2; exit 2; }
  case "$branch" in
    main|master|"$integ") echo "sf-adsd: refused: $branch is not a story branch; push only feature/, fix/ or docs/ branches" >&2; exit 2 ;;
    feature/?*|fix/?*|docs/?*) ;;
    *) echo "sf-adsd: refused: $branch does not start with feature/, fix/ or docs/" >&2; exit 2 ;;
  esac
  subject="$(git -C "$RUN_DIR" log -1 --format=%s "refs/heads/$branch" -- 2>/dev/null)"
  case "$subject" in
    "$key"|"$key"[!A-Za-z0-9]*) ;;
    "") echo "sf-adsd: the commit is missing: there is no local branch $branch with commits" >&2; exit 2 ;;
    *) echo "sf-adsd: the commit is missing: the last commit on $branch does not start with $key: $subject" >&2; exit 2 ;;
  esac
  if [[ "$(git -C "$RUN_DIR" branch --show-current 2>/dev/null)" == "$branch" ]]; then
    dirty="$(git -C "$RUN_DIR" -c core.quotePath=false status --porcelain --untracked-files=all -- force-app 2>/dev/null)"
    if [[ -n "$dirty" ]]; then
      echo "sf-adsd: files left in force-app (not committed on $branch):" >&2
      printf '%s\n' "$dirty" >&2; exit 2
    fi
  fi
  if [[ "$(cfg_git_mode)" == local ]]; then
    # git.mode local: no push and no GitHub. The person merges the branch into the integration branch.
    sha="$(git -C "$RUN_DIR" rev-parse "refs/heads/$branch")"
    log_event pr "$(jq -nc --arg s "$key" --arg u "local:$branch" --arg b "$branch" --arg base "$base" --arg h "$sha" \
      '{story: $s, url: $u, branch: $b, base: $base, head_sha: $h, mode: "local"}')"
    echo "Committed on $branch (git.mode local: nothing pushed, no pull request; it is merged into $integ by a person)"
    echo "local:$branch"
    return 0
  fi
  if ! out="$(GIT_TERMINAL_PROMPT=0 git -C "$RUN_DIR" push -u origin "$branch" 2>&1)"; then
    echo "sf-adsd: git push failed:" >&2; printf '%s\n' "$out" >&2
    echo "Push it yourself, then run this command again: git -C $(printf '%q' "$RUN_DIR") push -u origin $branch" >&2
    exit 4
  fi
  sha="$(git -C "$RUN_DIR" rev-parse "refs/heads/$branch")"
  if ! out="$(cd "$RUN_DIR" && gh pr list --head "$branch" --state open --json url --jq '.[0].url' 2>&1)"; then
    echo "sf-adsd: pushed $branch, but gh pr list failed: $out" >&2; exit 4
  fi
  url="$(printf '%s\n' "$out" | grep -E '^https?://' | tail -1)"
  if [[ -n "$url" ]]; then
    how="Pushed $branch; its open pull request is updated:"
  else
    if ! out="$(cd "$RUN_DIR" && { [[ -t 0 ]] || cat; } | gh pr create --base "$integ" --head "$branch" --title "$title" --body-file - 2>&1)"; then
      echo "sf-adsd: pushed $branch, but gh pr create failed: $out" >&2; exit 4
    fi
    url="$(printf '%s\n' "$out" | grep -E '^https?://' | tail -1)"
    [[ -n "$url" ]] || { echo "sf-adsd: pushed $branch, but gh pr create printed no URL: $out" >&2; exit 4; }
    how="Pushed $branch; pull request opened into $integ:"
  fi
  log_event pr "$(jq -nc --arg s "$key" --arg u "$url" --arg b "$branch" --arg base "$base" --arg h "$sha" \
    '{story: $s, url: $u, branch: $b, base: $base, head_sha: $h}')"
  echo "$how"
  echo "$url"
}
