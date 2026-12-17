# Editions: sf-adsd.json chooses the edition (stages), the tracker and the git mode.
set_cfg() { jq "$1" "$RUN/sf-adsd.json" > "$TMP/c.json" && mv "$TMP/c.json" "$RUN/sf-adsd.json"; }
new_run_folder
run /dev/null bash -c 'cd "$1" && "$2" edition' _ "$RUN" "$CLI"
expect "a config without edition keys is the full edition with Jira and pull requests" 0 "edition full"
expect "the default tracker is jira" 0 "tracker jira"
expect "the default git mode is pr" 0 "git.mode pr"
run /dev/null bash -c 'cd "$1" && "$2" stages' _ "$RUN" "$CLI"
expect "the full edition has five gates" 0 "gate5 5/5"
check "the full edition lists twelve stages in order" '[[ "$(awk "{print \$1}" <<<"$OUT" | tr "\n" " ")" == "setup refine gate1 design gate2 build gate3 qa gate4 release gate5 done " ]]'
set_cfg '.edition = "build"'
run /dev/null bash -c 'cd "$1" && "$2" stages' _ "$RUN" "$CLI"
check "the build edition starts from existing stories and has no deploy check" '[[ "$(awk "{print \$1}" <<<"$OUT" | tr "\n" " ")" == "setup intake design gate2 build gate3 qa gate4 done " ]]'
expect "the build edition numbers its gates 1 to 3" 0 "gate4 3/3"
expect "the build edition's first gate is the design" 0 "gate2 1/3"
run /dev/null bash -c 'cd "$1" && "$2" stages gate 3' _ "$RUN" "$CLI"
expect "stages gate prints the gate's place" 0 "2 of 3"
run /dev/null bash -c 'cd "$1" && "$2" stages next gate4' _ "$RUN" "$CLI"
expect "after the build edition's last gate comes done" 0 "done"
run /dev/null bash -c 'cd "$1" && "$2" stages gate 5' _ "$RUN" "$CLI"
expect "a gate the edition does not have fails" 1 "not in the build edition"
set_cfg '.edition = "plan"'
run /dev/null bash -c 'cd "$1" && "$2" stages' _ "$RUN" "$CLI"
check "the plan edition ends after the design" '[[ "$(awk "{print \$1}" <<<"$OUT" | tr "\n" " ")" == "setup refine gate1 design gate2 done " ]]'
expect "the plan edition has two gates" 0 "gate2 2/2"
run /dev/null bash -c 'cd "$1" && "$2" stages next refine' _ "$RUN" "$CLI"
expect "stages next prints the next stage" 0 "gate1"
set_cfg '.edition = "lite"'
run /dev/null bash -c 'cd "$1" && "$2" stages' _ "$RUN" "$CLI"
expect "an unknown edition fails" 2 "edition must be full, build or plan"
set_cfg '.edition = "full" | .tracker = "trello"'
run /dev/null bash -c 'cd "$1" && "$2" edition' _ "$RUN" "$CLI"
expect "an unknown tracker fails" 2 "tracker must be jira or files"
set_cfg '.tracker = "files" | .git.mode = "svn"'
run /dev/null bash -c 'cd "$1" && "$2" edition' _ "$RUN" "$CLI"
expect "an unknown git mode fails" 2 "git.mode must be pr or local"
set_cfg '.git.mode = "local"'
run /dev/null bash -c 'cd "$1" && "$2" edition' _ "$RUN" "$CLI"
expect "edition prints the chosen tracker" 0 "tracker files"
expect "edition prints the chosen git mode" 0 "git.mode local"
run /dev/null bash -c 'cd "$1" && "$2" state init --model m && "$2" state stage-start intake' _ "$RUN" "$CLI"
expect "intake is a stage the run can start" 0 "Run initialised"
