# Skills: frontmatter, the orchestrator's coverage of the process, and agent wiring.
for s in deliver refine design build qa release status setup; do
  f="$PLUGIN/skills/$s/SKILL.md"
  check "skill $s exists" '[[ -f "$f" ]]'
  [[ -f "$f" ]] || continue
  check "skill $s name matches its folder" 'sed -n "2,8p" "$f" | grep -qx "name: $s"'
  check "skill $s has a description" 'sed -n "2,8p" "$f" | grep -q "^description: ."'
done
D="$(cat "$PLUGIN"/skills/deliver/*.md 2>/dev/null)"
for st in setup refine gate1 design gate2 build qa gate3 release done; do
  check "deliver covers stage $st" 'grep -qw "$st" <<<"$D"'
done
check "the gate procedure marks the gate as awaited" 'grep -q "state await gate" "$PLUGIN/skills/deliver/gate.md"'
check "the gate procedure records the decision" 'grep -q "state gate" "$PLUGIN/skills/deliver/gate.md"'
check "deliver initialises the run with the model" 'grep -q "state init --model" "$PLUGIN/skills/deliver/SKILL.md"'
check "deliver logs questions before asking" 'grep -q "state await question" "$PLUGIN/skills/deliver/SKILL.md"'
wire() { grep -q "$2" "$PLUGIN/skills/$1/SKILL.md" 2>/dev/null; }
check "refine uses sf-analyst" 'wire refine sf-analyst'
check "design uses sf-architect" 'wire design sf-architect'
check "build uses the three developers" 'wire build sf-config-dev && wire build sf-apex-dev && wire build sf-lwc-dev'
check "qa uses reviewer, qa and writer" 'wire qa sf-reviewer && wire qa sf-qa && wire qa sf-tech-writer'
check "release records the deploy check and the PR" 'wire release "event deploy_check" && wire release "event pr"'
check "every stage records hand edits" '( for s in refine design build qa release; do wire $s "hand-edits" || exit 1; done )'
check "no skill names a server-prefixed tool" '! grep -rq "mcp__" "$PLUGIN/skills"'
