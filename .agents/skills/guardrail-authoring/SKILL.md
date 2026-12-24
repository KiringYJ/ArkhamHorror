---
name: guardrail-authoring
description: Create or update vendor-neutral project guardrails under .agents/guardrails and optionally generate thin Claude, Codex, or Antigravity hook/config adapters. Use when a user wants hookify-like behavior, safety rules, tool-use constraints, or repeatable enforcement without making a vendor-specific hook format the source of truth.
---

<!-- agent-workbench: managed portable-skill -->

# Guardrail Authoring

## Dispatch

Use the `guardrail-authoring` entry in `AI_AGENT_GUIDE.md`'s **Skill Model and Reasoning Routing** table and resolve the tier through the active platform binding. Use `peripheral` for edits to established rules and `research-math` for mathematical proof or status obligations, subject to the guide's `critical-proof` criterion.

## Workflow

1. Identify the behavior to prevent, require, or warn about. Capture the rule's intent, trigger, decision, and remediation message.
2. Choose guidance in the project-owned `AGENTS.md` for an instruction that calls for judgment, a guardrail document for a reusable rule, or a project-local executable hook for deterministic enforcement when needed.
3. Write reusable or enforced rules to `.agents/guardrails/<slug>.md` using the template below. Generate a vendor hook or configuration adapter only if explicitly requested. Keep the adapter thin and point it to the rule. Use `.claude/` for Claude Code, `.codex/` or project hook configuration for Codex, and `.agents/hooks.json` for Antigravity workspace hooks. Keep all artifacts project-local and avoid marketplace plugins.
4. Validate syntax for any generated JSON, TOML, shell, PowerShell, Python, or JavaScript.

## Guardrail Template

```markdown
# <Guardrail Name>

## Intent

What this rule protects.

## Applies When

- Tool, file, command, or workflow pattern that triggers the rule.

## Decision

- Allow, warn, block, or require confirmation.

## Message to Agent

Concise remediation instructions.

## Examples

- Blocked: `<bad example>`
- Allowed: `<good example>`

## Vendor Adapter Notes

- Claude:
- Codex:
- Antigravity:
```

## Reporting

Report the path of the canonical rule or project guidance, any adapters created, validation performed, and any remaining manual wiring.
