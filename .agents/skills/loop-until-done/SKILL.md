---
name: loop-until-done
description: Keep working on a requested task through bounded work, root-cause diagnosis, verification, and retry iterations until explicit completion criteria are met or a maximum iteration limit is reached. Use for Ralph-style self-correction without requiring Claude plugins, Codex plugins, Antigravity plugins, or hook support.
---

<!-- agent-workbench: managed portable-skill -->

# Loop Until Done

## Dispatch

Use the `loop-until-done` entry in `AI_AGENT_GUIDE.md`'s **Skill Model and Reasoning Routing** table and resolve the tier through the active platform binding. Classify each iteration's stages independently. Use `mixed` for difficult debugging and the guide's `research-math` and `critical-proof` criteria for mathematical work or a genuine mathematical impasse.

## Workflow

Read `AGENTS.md` and the guide it points to, if present. Establish the task and observable completion criteria. Use the project verification commands or infer them conservatively if no commands are documented. Default to five iterations unless the user sets another limit. Keep a short checklist only if useful.

Use a compatible built-in or installed bounded-loop workflow when available and consistent with the user's request and the following protocol. Otherwise run the protocol directly.

1. Inspect the current state before editing.
2. For a bug or unexplained failure, reproduce or precisely characterize it. Establish the root cause by testing a hypothesis or inspecting direct evidence before implementing a fix. If the cause remains uncertain, use the iteration to diagnose it and report the uncertainty if it persists.
3. Make the smallest reversible change that advances the task.
4. Verify the current claim, then inspect `git status --short` and the relevant diffs.
5. Stop when the completion criteria are satisfied. If verification fails, diagnose and retry within the limit. Revisit assumptions and try other authorized methods without changing the agreed deliverable. At the iteration limit, stop with the current evidence and remaining blockers.

## Hard Stops

Stop when the user cancels or replaces the task with an incompatible objective. Incorporate corrections, added constraints, and side questions while continuing the active task.

Pause any step that requires an unauthorized destructive, irreversible, production-affecting, credential-gated, or scope-changing action, or whose criteria are impossible or too ambiguous to proceed on evidence. Complete and verify independent authorized steps within the iteration limit. Stop when no such work remains.

## Reporting

Report iterations used, changed files, root-cause evidence when applicable, verification evidence, satisfied criteria, and remaining risks.
