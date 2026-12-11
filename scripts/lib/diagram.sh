# sf-adsd diagram [<type>] [--no-check]: diagram source on stdin -> Kroki image URL.
# URL form: <renderer>/<type>/svg/<zlib deflate of the source, URL-safe base64>.

diagram_main() {
  local type="mermaid" check=1 arg
  for arg in "$@"; do
    case "$arg" in
      --no-check) check=0 ;;
      *) type="$arg" ;;
    esac
  done
  if [[ ! "$type" =~ ^[a-z0-9]+$ ]]; then
    echo "sf-adsd diagram: invalid diagram type '$type' (lowercase letters and digits only)" >&2; exit 2
  fi
  require_run_folder
  local renderer encoded url
  renderer="$(jq -r '.diagrams.renderer // "https://kroki.io"' "$RUN_DIR/sf-adsd.json")" || exit 3
  renderer="${renderer%/}"
  encoded="$(/usr/bin/perl -MIO::Compress::Deflate=deflate -MMIME::Base64=encode_base64 -e '
    binmode STDIN; local $/; my $src = <STDIN>; $src = "" unless defined $src;
    if ($src !~ /\S/) { exit 4 }
    my $z; deflate(\$src => \$z) or die "deflate failed\n";
    my $b = encode_base64($z, ""); $b =~ tr{+/}{-_}; print $b;')"
  case $? in
    0) ;;
    4) echo "No diagram source on stdin" >&2; exit 2 ;;
    *) echo "sf-adsd diagram: could not encode the source" >&2; exit 1 ;;
  esac
  url="$renderer/$type/svg/$encoded"
  if [[ "$check" == 1 ]]; then
    local tmp code
    tmp="$(mktemp "${TMPDIR:-/tmp}/sf-adsd-diagram.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
    code="$(curl -sS -o "$tmp" -w '%{http_code}' "$url")" || code="${code:-000}"
    if [[ "$code" != 200 ]]; then
      echo "Diagram did not render (HTTP $code):" >&2
      head -n 20 "$tmp" >&2
      rm -f "$tmp"
      exit 1
    fi
    rm -f "$tmp"
  fi
  printf '%s\n' "$url"
}
