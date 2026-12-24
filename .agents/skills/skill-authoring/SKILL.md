---
name: skill-authoring
description: Create or update portable Agent Skills under .agents/skills with concise SKILL.md instructions and optional scripts, references, or assets. Use when a user wants skill-creator behavior that works across Codex, Antigravity, Claude Code, OpenCode, or other agents without relying on one vendor's built-in creator.
---

<!-- agent-workbench: managed portable-skill -->

# Skill Authoring

## Dispatch

Use the `skill-authoring` entry in `AI_AGENT_GUIDE.md`'s **Skill Model and Reasoning Routing** table and resolve the tier through the active platform binding. Use `peripheral` for routine entrypoint edits and `mixed` for difficult runtime or safety-policy decisions.

## Workflow

1. Use a compatible built-in skill creator when available and consistent with the standard project-local format below. Otherwise run this workflow directly.
2. Gather concrete trigger examples and identify the repeated task the skill should improve.
3. Create or update the smallest useful skill at `.agents/skills/<skill-name>/SKILL.md`. Use vendor-specific locations only as discovery mirrors. Use a short, action-oriented name under 64 characters with lowercase letters, digits, and hyphens. Match the directory name exactly to the `name` field.
4. Put YAML frontmatter first. Use only `name` and `description` unless a target vendor explicitly requires additional fields. Include what the skill does and when users should invoke it in `description` so it can be discovered.
5. Write concise, imperative instructions. Add `scripts/`, `references/`, or `assets/` only when they materially reduce repeated work or increase reliability. Keep detailed reference files one level deep under `references/`.
6. Run any added or changed scripts and validate the frontmatter, including placement and required fields.

## Skill Template

```markdown
---
name: <skill-name>
description: <what the skill does and when to use it>
---

# <Human Title>

## Workflow

1. ...
```

## Quality Bar

Keep skills concise, non-obvious, reusable, project-safe, and actionable.

## Reporting

Report the skill path, intended trigger examples, optional resources added, validation performed, and any vendor-specific mirror that still needs to be generated.
