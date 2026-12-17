# Subagent files: frontmatter, sections, and nothing domain-specific.
AGENTS="sf-analyst sf-architect sf-config-dev sf-apex-dev sf-lwc-dev sf-reviewer sf-qa sf-tech-writer"
for a in $AGENTS; do
  f="$PLUGIN/agents/$a.md"
  check "$a exists" '[[ -f "$f" ]]'
  [[ -f "$f" ]] || continue
  check "$a name matches its file" 'sed -n "2,12p" "$f" | grep -qx "name: $a"'
  check "$a has a description" 'sed -n "2,12p" "$f" | grep -q "^description: ."'
  case "$a" in sf-qa|sf-tech-writer|sf-config-dev) m=sonnet ;; *) m=inherit ;; esac
  check "$a runs on model $m" 'sed -n "2,12p" "$f" | grep -qx "model: $m"'
  for s in Role Inputs Steps Rules Result; do
    check "$a has a $s section" 'grep -qx "## $s" "$f"'
  done
  check "$a result block names status, questions, outputs, events" '( for k in status: questions: outputs: events:; do grep -q "^$k" "$f" || exit 1; done )'
done
for a in sf-analyst sf-architect sf-reviewer sf-qa; do
  check "$a cannot edit files" 'grep -q "^disallowedTools: Write, Edit, MultiEdit, NotebookEdit" "$PLUGIN/agents/$a.md"'
done
for t in jira/story.md confluence/how-it-works.md confluence/technical-design.md; do
  check "template $t exists" '[[ -s "$PLUGIN/templates/$t" ]]'
done
hits="$(grep -rnE '\bCase\b|[Tt]riage|Knowledge__kav|Lightning Knowledge|draft repl|[Ss]ervice desk|[Nn]orthbay' "$PLUGIN/agents" "$PLUGIN/skills" "$PLUGIN/templates" 2>/dev/null)"
check "no domain-specific words in agents, skills or templates" '[[ -z "$hits" ]] || { echo "$hits"; false; }'
# The analyst reads done and open Jira work and the run's Confluence space.
check "the analyst reads done Jira issues" 'grep -q "statusCategory = Done" "$PLUGIN/agents/sf-analyst.md"'
check "the analyst excludes the run's own issues from open work" 'grep -qF "(labels IS EMPTY OR labels != sf-adsd)" "$PLUGIN/agents/sf-analyst.md"'
check "the analyst searches the run's Confluence space" 'grep -q "searchConfluence" "$PLUGIN/agents/sf-analyst.md"'
check "the analyst returns a jira_history event" 'grep -q "jira_history" "$PLUGIN/agents/sf-analyst.md"'
check "the customizations table has a Jira column" 'grep -qF "| Jira" "$PLUGIN/agents/sf-analyst.md"'
# The architect adds the technical stories, a build order with components and dependencies, and rendered diagrams.
A="$PLUGIN/agents/sf-architect.md"
for t in "Technical:" "depends on" "components" "sf-adsd diagram" "parentContentId" "createJiraIssue" "getContentFormatGuide" "language-mermaid"; do
  check "the architect contains: $t" 'grep -qF -- "$t" "$A"'
done
check "the architect's build order has the columns the gate and build rely on" 'grep -qF "key | layers | main object | components | depends on | design sections" "$A"'
check "the architect finds its technical stories again on a re-run" 'grep -qF "summary ~ \"Technical:\"" "$A"'
check "the architect no longer plans access as build step 1" '! grep -qF "Plan access first" "$A"'
# 0.4.0: only the plugin's own Atlassian server, local design sections, build notes, Salesforce notes.
old="$(grep -rnE 'getConfluencePage|createConfluencePage|updateConfluencePage|addCommentToJiraIssue|getTransitionsForJiraIssue|searchConfluenceUsingCql|getVisibleJiraProjects|getConfluenceSpaces|createIssueLink' "$PLUGIN/agents" "$PLUGIN/skills" | grep -v toolName)"
check "agents and skills name no tool of the old Atlassian connector" '[[ -z "$old" ]] || { echo "$old"; false; }'
for a in $AGENTS; do
  check "$a uses only the plugin's Atlassian server" 'grep -qF "mcp__plugin_sf-adsd_atlassian__" "$PLUGIN/agents/$a.md"'
done
for a in sf-config-dev sf-apex-dev sf-lwc-dev; do
  check "$a reads its design sections from the local copy" 'grep -qF "sf-adsd design-section" "$PLUGIN/agents/$a.md"'
  check "$a reads the build notes" 'grep -qF ".sf-adsd/build-notes.md" "$PLUGIN/agents/$a.md"'
  check "$a returns what it learned" 'grep -q "^learned:" "$PLUGIN/agents/$a.md"'
done
check "the apex developer takes a chain of stories with a branch plan" 'grep -qF "<KEY> → <branch> → <base>" "$PLUGIN/agents/sf-apex-dev.md"'
check "the apex developer sends email outside the save" 'grep -qF "Queueable" "$PLUGIN/agents/sf-apex-dev.md"'
check "the config developer knows the Path master record type" 'grep -qF "__MASTER__" "$PLUGIN/agents/sf-config-dev.md"'
check "the architect writes the design's Markdown copy" 'grep -qF ".sf-adsd/design-page.md" "$A"'
check "the tech writer updates pages with a snapshot token" 'grep -qF "snapshotToken" "$PLUGIN/agents/sf-tech-writer.md"'
check "the reviewer does not call the run's own failures pre-existing" 'grep -qF "never \`preexisting_test_failures\`" "$PLUGIN/agents/sf-reviewer.md"'
T="$PLUGIN/templates/confluence/technical-design.md"
for t in "erDiagram" "Data model" "depends on" "components" "adds nothing"; do
  check "the design template contains: $t" 'grep -qF -- "$t" "$T"'
done
# Access to what user stories create goes in the pages story; the data-model story holds object and field access only.
check "the architect puts user-story component access in the pages story" 'grep -qF "Apex class access" "$A" && grep -qF "object and field access only" "$A"'
check "the architect moves a shared permission set to the pages story" 'grep -qF "a permission set goes to the pages story, never the data-model story" "$A"'
check "the architect lists permission-set files in components" 'grep -qF "every permission-set file" "$A"'
check "the design template puts user-story component access in the pages story" 'grep -qF "Apex class access" "$T" && grep -qF "object and field access only" "$T"'
# Developer agents never push or switch branches; sf-config-dev may switch only to the branches of a branch plan.
check "sf-config-dev takes a branch plan for grouped stories" 'grep -qF "branch plan" "$PLUGIN/agents/sf-config-dev.md" && grep -qF "exactly the branches it names, one story per branch, in order" "$PLUGIN/agents/sf-config-dev.md"'
for a in sf-config-dev sf-apex-dev sf-lwc-dev; do
  check "$a never pushes" 'grep -qi "never push" "$PLUGIN/agents/$a.md"'
done
check "sf-lwc-dev never switches branches, sf-apex-dev only as a branch plan says" 'grep -qF "Never push, switch branches" "$PLUGIN/agents/sf-lwc-dev.md" && grep -qF "Switch branches only as a branch plan says" "$PLUGIN/agents/sf-apex-dev.md" && grep -qF "Never push" "$PLUGIN/agents/sf-apex-dev.md"'
# Review & QA: dropped stories are left out, technical stories are checked, the notes go on the docs/ branch, the how-it-works page has a diagram.
check "sf-qa skips dropped stories" 'grep -qF "dropped" "$PLUGIN/agents/sf-qa.md"'
check "sf-qa checks the technical stories' criteria" 'grep -qF "Technical:" "$PLUGIN/agents/sf-qa.md"'
check "sf-reviewer diffs from the build base on the integration branch" 'grep -qF "integration branch" "$PLUGIN/agents/sf-reviewer.md" && grep -qF "dropped" "$PLUGIN/agents/sf-reviewer.md"'
W="$PLUGIN/agents/sf-tech-writer.md"
for t in "sf-adsd diagram" "parentContentId" "docs/<EPIC-KEY>" "language-mermaid" "getContentFormatGuide"; do
  check "the tech writer contains: $t" 'grep -qF -- "$t" "$W"'
done
check "the how-it-works template has a user-view diagram" 'grep -qF "sf-adsd diagram" "$PLUGIN/templates/confluence/how-it-works.md" && grep -qF "language-mermaid" "$PLUGIN/templates/confluence/how-it-works.md"'
# The pages story owns the access to user-story components, so it is empty only with neither pages nor access.
check "the architect skips the pages story only with no page changes and no component access" 'grep -qF "no page changes and no component access to give" "$A" && ! grep -qF "(for example, no page changes)" "$A"'
check "the design template skips the pages story only with no page changes and no component access" 'grep -qF "no page changes and no component access to give" "$T"'
check "check_blocked names the pages story too" 'grep -qF "pages story" "$PLUGIN/agents/sf-config-dev.md" && sed -n "/check_blocked/p" "$PLUGIN/skills/build/SKILL.md" | grep -qF "pages story"'
# 0.6.0: with the files tracker every agent works from tracker-files.md.
for a in $AGENTS; do
  check "$a follows tracker-files.md with the files tracker" 'grep -qF "skills/deliver/tracker-files.md" "$PLUGIN/agents/$a.md"'
done
