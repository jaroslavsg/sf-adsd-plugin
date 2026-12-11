# Run-folder templates.
S="$PLUGIN/templates/run-folder/settings.json"
check "settings template is valid JSON" 'jq -e . "$S" >/dev/null'
check "settings template enables the four plugins" '[[ "$(jq -c "[.enabledPlugins | to_entries[] | select(.value) | .key] | sort" "$S")" == "[\"experience-lwc@salesforce\",\"salesforce-code-quality@salesforce\",\"salesforce-development@salesforce\",\"sf-adsd@sf-adsd\"]" ]]'
check "settings template knows both marketplaces" '[[ "$(jq -r "[.extraKnownMarketplaces[].source.repo] | sort | join(\" \")" "$S")" == "forcedotcom/sf-skills jaroslavsg/sf-adsd-plugin" ]]'
check "settings template denies pushes to main" 'jq -e ".permissions.deny | index(\"Bash(git push*main*)\")" "$S" >/dev/null'
check "settings template denies force pushes" 'jq -e ".permissions.deny | index(\"Bash(git push --force*)\")" "$S" >/dev/null'
check "settings template allows the Atlassian server" 'jq -e ".permissions.allow | index(\"mcp__plugin_sf-adsd_atlassian\")" "$S" >/dev/null'
check "run config template is valid JSON" 'jq -e ".orgAlias == \"\" and .jira.projectKey == \"\" and .diagrams.renderer == \"https://kroki.io\" and (has(\"confluence\") | not)" "$PLUGIN/templates/run-folder/sf-adsd.json" >/dev/null'
check "fallback MCP template is valid JSON" 'jq -e ".mcpServers.atlassian.url | startswith(\"https://mcp.atlassian.com/\")" "$PLUGIN/templates/run-folder/mcp.json" >/dev/null'
check "setup skill exists and is user-only" 'grep -q "^disable-model-invocation: true" "$PLUGIN/skills/setup/SKILL.md"'
