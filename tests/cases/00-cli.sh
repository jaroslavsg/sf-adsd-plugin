# The CLI entry point.
run /dev/null "$CLI" --help
expect "help lists the subcommands" 0 "state" 
expect "help lists hook" 0 "hook"
run /dev/null "$CLI" no-such-command
expect "unknown subcommand exits 2" 2 "Unknown command: no-such-command"
run /dev/null "$CLI" root
expect "root prints the plugin folder" 0 "$PLUGIN"
run /dev/null "$CLI" --help
expect "help lists story-done" 0 "sf-adsd story-done <key> <branch> <base> <title>"
expect "help lists design-section" 0 "sf-adsd design-section [<heading text>...]"
