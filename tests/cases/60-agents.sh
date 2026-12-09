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
