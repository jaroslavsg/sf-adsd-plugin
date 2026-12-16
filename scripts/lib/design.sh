# sf-adsd design-section: the run's design page, as the Markdown copy the architect writes at design
# (.sf-adsd/design-page.md), so a developer agent reads only its own sections.

# design_index <file>: one line per Markdown heading outside fenced code blocks:
# first line TAB last line of its section TAB level TAB heading text. A section ends before the next
# heading of the same or a higher level.
design_index() {
  awk '
    BEGIN { infence = 0; n = 0 }
    {
      line = $0; sub(/\r$/, "", line)
      match(line, /^ */); rest = substr(line, RLENGTH + 1)
      if (RLENGTH <= 3 && (substr(rest, 1, 3) == "```" || substr(rest, 1, 3) == "~~~")) {
        ch = substr(rest, 1, 1); k = 0
        while (substr(rest, k + 1, 1) == ch) k++
        if (!infence) { infence = 1; fch = ch; flen = k; next }
        if (ch == fch && k >= flen && substr(rest, k + 1) ~ /^[ \t]*$/) { infence = 0; next }
      }
      if (infence || RLENGTH > 3) next
      if (match(rest, /^#+/) && RLENGTH <= 6) {
        lvl = RLENGTH; text = substr(rest, lvl + 1)
        if (text != "" && text !~ /^[ \t]/) next
        gsub(/\t/, " ", text); sub(/^ +/, "", text); sub(/ +#+ *$/, "", text); sub(/^#+ *$/, "", text); sub(/ +$/, "", text)
        n++; start[n] = NR; level[n] = lvl; title[n] = text
      }
    }
    END {
      for (i = 1; i <= n; i++) {
        last = NR
        for (j = i + 1; j <= n; j++) if (level[j] <= level[i]) { last = start[j] - 1; break }
        print start[i] "\t" last "\t" level[i] "\t" title[i]
      }
    }' "$1"
}

# design_outline <index>: the headings, indented by level.
design_outline() {
  awk -F'\t' '
    { l[NR] = $3; t[NR] = $4; if (min == "" || $3 < min) min = $3 }
    END { for (i = 1; i <= NR; i++) { s = ""; for (k = min; k < l[i]; k++) s = s "  "; print s t[i] } }' <<<"$1"
}

design_section_main() {
  require_run_folder
  local file="$RUN_DIR/.sf-adsd/design-page.md" index name matches s e lvl text printed="" first=1 rc=0
  if [[ ! -f "$file" ]]; then
    echo "sf-adsd: no design page copy at .sf-adsd/design-page.md; the architect writes it at design. Read the design page in Confluence instead." >&2
    exit 1
  fi
  index="$(design_index "$file")"
  if [[ $# -eq 0 ]]; then
    [[ -n "$index" ]] && design_outline "$index"
    return 0
  fi
  for name in "$@"; do
    matches="$(SF_ADSD_Q="$name" awk -F'\t' 'index(tolower($4), tolower(ENVIRON["SF_ADSD_Q"])) > 0' <<<"$index")"
    if [[ -z "$name" || -z "$matches" ]]; then
      echo "sf-adsd: no heading matches \"$name\" in .sf-adsd/design-page.md. Headings:" >&2
      [[ -n "$index" ]] && design_outline "$index" >&2
      rc=1; continue
    fi
    while IFS=$'\t' read -r s e lvl text; do
      # A section already printed, on its own or inside a larger one, is printed once.
      awk -v s="$s" '{ split($0, r, " "); if (s >= r[1] && s <= r[2]) found = 1 } END { exit !found }' <<<"$printed" && continue
      printed="$printed$s $e"$'\n'
      [[ $first == 1 ]] || echo
      first=0
      awk -v s="$s" -v e="$e" 'NR >= s && NR <= e { buf[++n] = $0 } END { while (n > 0 && buf[n] ~ /^[ \t\r]*$/) n--; for (i = 1; i <= n; i++) print buf[i] }' "$file"
    done <<<"$matches"
  done
  return "$rc"
}
