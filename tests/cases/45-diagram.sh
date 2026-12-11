# sf-adsd diagram: diagram source on stdin -> Kroki image URL, optionally checked with curl (faked).
new_run_folder
SRC="$TMP/diagram-src.txt"
printf '%s\n' 'flowchart LR' '  A["Pay & go \"now\" 100%"] --> B[Rīga]' > "$SRC"
dia() { run /dev/null bash -c 'cd "$1" && shift && "$@"' _ "$RUN" "$@"; }
dia_in() { local f="$1"; shift; dia bash -c '"$@" < "$0"' "$f" "$@"; }

dia_in "$SRC" "$CLI" diagram --no-check
expect "diagram prints a mermaid svg URL" 0 "https://kroki.io/mermaid/svg/"
URL="$OUT"
DECODED="$TMP/diagram-decoded.txt"
printf '%s' "${URL##*/}" | /usr/bin/perl -MMIME::Base64 -MIO::Uncompress::Inflate=inflate -e '
  local $/; my $s = <STDIN>; $s =~ tr{-_}{+/}; my $z = decode_base64($s); my $out;
  inflate(\$z => \$out) or die "inflate failed"; binmode STDOUT; print $out;' > "$DECODED"
check "diagram URL round-trips the source byte for byte" 'cmp -s "$SRC" "$DECODED"'
check "diagram URL has no spaces or newlines" '[[ "$URL" != *[[:space:]]* ]]'

jq '.diagrams.renderer = "http://localhost:8000/"' "$RUN/sf-adsd.json" > "$RUN/sf-adsd.json.new" && mv "$RUN/sf-adsd.json.new" "$RUN/sf-adsd.json"
dia_in "$SRC" "$CLI" diagram --no-check
expect "diagram uses the renderer from sf-adsd.json" 0 "http://localhost:8000/mermaid/svg/"
jq 'del(.diagrams)' "$RUN/sf-adsd.json" > "$RUN/sf-adsd.json.new" && mv "$RUN/sf-adsd.json.new" "$RUN/sf-adsd.json"

dia_in "$SRC" "$CLI" diagram bpmn --no-check
expect "diagram takes a type" 0 "https://kroki.io/bpmn/svg/"
dia_in "$SRC" "$CLI" diagram 'bad type' --no-check
expect "diagram rejects a bad type" 2 "type"
dia_in /dev/null "$CLI" diagram --no-check
expect "diagram without source exits 2" 2 "No diagram source on stdin"

cat > "$TMP/curl-200.sh" <<'SH'
respond() { printf '200'; }
SH
cat > "$TMP/curl-400.sh" <<'SH'
respond() { printf 'Syntax error in graph\n' > "$CURL_OUT"; printf '400'; }
SH
export FAKE_CURL_SCENARIO="$TMP/curl-200.sh"
dia_in "$SRC" "$CLI" diagram
expect "diagram check passes on HTTP 200" 0 "https://kroki.io/mermaid/svg/"
check "diagram check called curl once with the URL" '[[ "$(grep -c "^curl " "$FAKE_CURL_LOG")" == 1 ]] && grep -qF "https://kroki.io/mermaid/svg/" "$FAKE_CURL_LOG"'
export FAKE_CURL_SCENARIO="$TMP/curl-400.sh"
dia_in "$SRC" "$CLI" diagram
expect "diagram check fails on HTTP 400 and shows the body" 1 "Syntax error in graph"
check "diagram failure says the HTTP code" 'grep -qF "Diagram did not render (HTTP 400)" <<<"$OUT"'
export FAKE_CURL_SCENARIO=/dev/null
