---
name: commit-workflow
description: Prepare, verify, stage, and create atomic one-logical-change git commits with Conventional Commit subjects, enabled pre-commit hooks, and optional Lore trailers. Use when a user asks to commit, prepare a commit, write a commit message, push, or open a PR, replacing vendor-specific commit command plugins with a portable project workflow.
---

<!-- agent-workbench: managed portable-skill -->

# Commit Workflow

## Dispatch

Use the `commit-workflow` entry in `AI_AGENT_GUIDE.md`'s **Skill Model and Reasoning Routing** table and resolve the tier through the active platform binding. Use `technical` for ambiguous scope or divergence and `mixed` for difficult technical conflict analysis. The parent owns Git actions.

## Workflow

1. Read `AGENTS.md` and the guide it points to, if present. Identify which Git actions the user authorized. A request for a commit message authorizes drafting it. Commit, push, and PR creation each require an explicit request.
2. Run `git status --short`. Inspect candidate changes, including any already staged content. Stop and report secrets, credentials, or unrelated destructive changes without reproducing sensitive material.
3. Identify one atomic change to commit. Leave unrelated edits outside it. If pre-existing staged changes make that scope unsafe, resolve the staging scope without overwriting user changes before committing.
4. Run the project checks documented in `AGENTS.md` when practical. If staging is in scope, follow the guide's **Git and Change Management** rules and stage only reviewed files or hunks. Use broad staging such as `git add .` or `git add -A` only if explicitly requested and the full candidate diff has been reviewed.
5. Before committing, re-run `git status --short` and inspect the staged diff. Confirm that the staged content matches the intended commit and its verification.
6. Write the commit message as described below. For an authorized commit, keep all hooks enabled. If a hook fails, diagnose and fix the cause within scope, then recheck any resulting changes and retry. Report an unresolved failure if it requires an out-of-scope fix.
7. Carry out an authorized push or PR creation when its prerequisites are in place. Follow the guide's **Security and Safety** rules for external writes and destructive Git actions.

## Commit Message

Use an intent-oriented Conventional Commit subject in the form `<type>[optional scope]: <why this change exists>`. For a non-trivial change, add a concise body. Include Lore trailers when they record useful decision context.

```text
Constraint: <external constraint>
Rejected: <alternative> | <reason>
Confidence: <low|medium|high>
Scope-risk: <narrow|moderate|broad>
Tested: <verification>
Not-tested: <known gap>
```

## Reporting

Report the resulting commit hash if created, files included, verification and hook outcomes, and the status of any requested push or PR. For a preparation request, provide the requested draft or reviewed scope.
