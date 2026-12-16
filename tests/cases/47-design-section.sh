# sf-adsd design-section: the outline and named sections of .sf-adsd/design-page.md.
new_run_folder
cli() { run /dev/null bash -c 'cd "$1" && shift && "$@"' _ "$RUN" "$@"; }
cli "$CLI" design-section
expect "design-section without the copy exits 1" 1 "the architect writes it at design"
mkdir -p "$RUN/.sf-adsd"
cat > "$RUN/.sf-adsd/design-page.md" <<'MD'
# Booking upgrades design

Intro text.

## Data model

Objects and fields.

### Upgrade__c

| Field | Type |
|---|---|
| Status__c | Picklist |

```bash
# Not a heading inside a fence
## Neither is this
```

## Automation ##

Flows here.

~~~~
## Not a heading in a tilde fence
~~~
## Still inside: the closing fence is shorter
~~~~

### Decision 13: Apex for eligibility

Why Apex.

#### Notes

Deep note.

## Pages

Record page.
MD
cli "$CLI" design-section
expect "the outline lists the headings" 0 "Booking upgrades design"
check "the outline indents by level" 'grep -qx "    Decision 13: Apex for eligibility" <<<"$OUT" && grep -qx "Booking upgrades design" <<<"$OUT"'
check "the outline drops a closing hash sequence" 'grep -qx "  Automation" <<<"$OUT"'
expect "the outline leaves out headings inside fences" 0 "Pages" "Not a heading"
check "the outline has one line per heading" '[[ "$(grep -c . <<<"$OUT")" == 7 ]]'

cli "$CLI" design-section "data MODEL"
expect "a section is found case-insensitively" 0 "## Data model"
expect "a section includes its subsections and fenced code" 0 "## Neither is this"
expect "a section ends at the next heading of the same level" 0 "| Status__c | Picklist |" "Flows here."

cli "$CLI" design-section "Decision 13"
expect "a subsection ends at a heading of a higher level" 0 "Deep note." "Record page."
check "a section starts at its heading" '[[ "$(head -1 <<<"$OUT")" == "### Decision 13: Apex for eligibility" ]]'

cli "$CLI" design-section Pages Upgrade__c
check "several sections print in the order given" '[[ "$(grep -E "^(## Pages|### Upgrade__c)$" <<<"$OUT" | tr "\n" "|")" == "## Pages|### Upgrade__c|" ]]'

cli "$CLI" design-section Automation "Decision 13" automation
check "a section inside one already printed is printed once" '[[ "$(grep -c "^### Decision 13" <<<"$OUT")" == 1 && "$(grep -c "^## Automation" <<<"$OUT")" == 1 ]]'

cli "$CLI" design-section Pages "No such heading"
expect "an unknown heading exits 1" 1 'no heading matches "No such heading"'
expect "an unknown heading prints the outline" 1 "  Data model"
run /dev/null bash -c 'cd "$1" && "$2" design-section "No such heading" 2>/dev/null' _ "$RUN" "$CLI"
check "the outline for an unknown heading goes to stderr" '[[ $RC == 1 && -z "$OUT" ]]'
