---
name: sync-agent-workbench
description: Synchronize, audit, or repair composable agent-workbench policy in a project. Use when a user wants canonical AI_AGENT_GUIDE.md, a project-owned AGENTS.md, project-selected profiles, portable prompts, and standard Agent Skills without depending on a marketplace, plugin, global config, or submodule.
---

<!-- agent-workbench: managed portable-skill -->

# Sync Agent Workbench

## Dispatch

Use the `sync-agent-workbench` row of the guide's **Skill Model and Reasoning Routing** table and the active platform binding when present. The parent owns the workflow. Use `technical` for nontrivial reconciliation and `mixed` for complex provenance or local-edit conflicts.

## Workflow

Select the requested mode before following the [upstream sync prompt](https://raw.githubusercontent.com/KiringYJ/agent-workbench/main/prompts/sync-agent-workbench.md). Use `prompts/sync-agent-workbench.md` from the requested checkout or source revision, or `.agents/prompts/sync-agent-workbench.md` for an installed copy that matches it. Respect the configured source and any explicit ref. Install means first sync.

Follow **Shared decision process** in that prompt, including mode limits, ownership, ledger validation and verification. Audit is read-only. Repair excludes routine upgrades. If the matching prompt cannot be read, report the gap and leave files unchanged.

Use the helper scripts from the same source revision. Keep `scripts/managed_paths.rb` alongside `scripts/migrate_lockfile.rb` and `scripts/verify_skill_mirror.rb`.

Apply the prompt's **Skill selection** before reconciling skills. Preview the saved selection with the mirror verifier's `--list` option. Keep licenses and notices with the selected skills. A pack removed from the project selection is a local deselection, even while its skills remain registered upstream.
