# The files tracker: epics, stories and bugs, and pages, kept in .sf-adsd/tracker/ when tracker is files.
new_run_folder
jq '.tracker = "files"' "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"
T() { run /dev/null bash -c 'cd "$1" && shift && "$@"' _ "$RUN" "$CLI" "$@"; }
TIN() { local input="$1"; shift; run /dev/null bash -c 'cd "$1" && shift && printf "%s" "$IN" | "$@"' _ "$RUN" "$CLI" "$@"; }
export IN
IN="The business wants a booking upgrade."
TIN "$IN" item add epic Booking upgrade
expect "item add prints a key from the Jira project key" 0 "PRAC-1"
IN=$'As an agent I want to upgrade a booking.\n\nAC-1: the upgrade is saved.'
TIN "$IN" item add story --parent PRAC-1 --label sf-adsd Upgrade a booking
expect "keys count up" 0 "PRAC-2"
T item get PRAC-2
expect "item get shows the summary" 0 "# PRAC-2: Upgrade a booking"
expect "item get shows type, status and parent" 0 "type: story · status: To Do · parent: PRAC-1 · labels: sf-adsd"
expect "item get shows the body as given" 0 "AC-1: the upgrade is saved."
T item status PRAC-2 In Progress
expect "item status sets a status of several words" 0 "PRAC-2: In Progress"
IN="AC-1 passed: record 001 saved."
TIN "$IN" item comment PRAC-2
T item get PRAC-2
expect "item get shows comments" 0 "AC-1 passed: record 001 saved."
IN=$'New body.'
TIN "$IN" item update PRAC-2 --summary "Upgrade a booking online"
T item get PRAC-2
expect "item update replaces the summary and body" 0 "# PRAC-2: Upgrade a booking online" "AC-1: the upgrade is saved."
IN=""
TIN "" item add bug --parent PRAC-2 --label sf-adsd Upgrade not saved
T item list --label sf-adsd
expect "item list filters by label" 0 "PRAC-3  bug  To Do  Upgrade not saved" "PRAC-1"
T item list --type story
expect "item list filters by type" 0 "PRAC-2  story  In Progress  Upgrade a booking online" "PRAC-3"
T item list --parent PRAC-2
expect "item list filters by parent" 0 "PRAC-3" "PRAC-2  story"
T item get PRAC-99
expect "an unknown key fails" 1 "no item PRAC-99"
T item add task Something
expect "an unknown type fails" 2 "epic, story or bug"
IN=$'# Technical design\n\n## Data model\n'
TIN "$IN" page put technical-design
expect "page put saves a page" 0 "technical-design"
T page get technical-design
expect "page get prints it" 0 "## Data model"
T page list
expect "page list names the pages" 0 "technical-design"
T page put "../x"
expect "a page name with a path fails" 2 "letters, digits"
T item export "$RUN/docs/sf-adsd/PRAC-1"
check "export writes one file per item" '[[ -f "$RUN/docs/sf-adsd/PRAC-1/PRAC-2.md" ]] && grep -qF "# PRAC-2: Upgrade a booking online" "$RUN/docs/sf-adsd/PRAC-1/PRAC-2.md"'
check "export writes the pages" 'grep -qF "## Data model" "$RUN/docs/sf-adsd/PRAC-1/pages/technical-design.md"'
check "export writes an index" 'grep -qF "PRAC-3" "$RUN/docs/sf-adsd/PRAC-1/README.md"'
# Without a Jira project key the keys are RUN-<n>.
new_run_folder
jq '.tracker = "files" | del(.jira)' "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"
TIN "" item add epic Something
expect "without a project key items are RUN-<n>" 0 "RUN-1"
