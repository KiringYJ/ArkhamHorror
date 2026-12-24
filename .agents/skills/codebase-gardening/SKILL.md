---
name: codebase-gardening
description: Identify dead code, redundant abstractions, unused dependencies and hidden invariants, mine bug history for regression tests, or perform verified behavior-preserving cleanup. Use for repository gardening and focused simplification. Use knowledge-audit for prose governance.
---

<!-- agent-workbench: managed portable-skill -->

# Codebase Gardening

## Dispatch

Use the `codebase-gardening` entry in `AI_AGENT_GUIDE.md`'s **Skill Model and Reasoning Routing** table and the active platform binding. Escalate shared invariants, compatibility decisions and proof obligations by substance.

## Bound the work

Interpret mode and scope as request shorthand. Default to a read-only `audit` across the requested tree. Inspect sources, history and existing results only. Skip commands that write, including cache-producing checks. Return findings in chat. A read-only request overrides every other mode.

For authorized work, `evaluate` checks candidates in isolation, `enforce` adds regression coverage, `prune` simplifies supported candidates and `full` combines those stages after audit. Respect existing limits on dependencies, deletions, cost and external actions. Preserve unrelated edits. Never set a deletion quota.

Record revision, dirty paths, boundaries, entry points and observable contracts. Separate generated outputs, fixtures and vendored code. Trace production and test behavior separately. Select the relevant passes or survey all for a general audit.

## Investigate candidates

| Scope | Evidence to seek |
| --- | --- |
| Dead code | Trace imports and calls from public exports, CLIs, scripts, build and CI. Check reflection, registries, plugins, callbacks, dynamic paths, feature flags, platform variants, migrations and external consumers. Zero local hits alone imply uncertain reachability. |
| Redundancy | Compare preconditions, errors, ordering, side effects and ownership across lookalikes. Retain deliberate independent oracles and compatibility wrappers. |
| Dependencies | Trace direct, optional, development and build uses through manifests, lockfiles and runtime loading. Check packaging and supported configurations before recommending removal. |
| Historical bugs | Sample fix commits with their diffs and tests. Recover a minimal failing input and expected result where supported. Generalize to a property only with a justified domain and independent oracle. |
| Hidden invariants | Trace assumptions across producers and consumers. Seek a boundary case or counterexample. Distinguish observations, tested properties and proofs. |
| Comments | Compare promises to actual behavior and history. Preserve intent, public docs, directives, licenses and unusual constraints. |
| Architecture | Look for data representations that eliminate special cases. Check compatibility at serialization, persistence and API boundaries. |

## Validate before changing behavior-sensitive code

State a short plan and establish the baseline with relevant existing checks. Where coverage is missing, characterize public behavior first. For bug regressions demonstrate failure on the old behavior or a controlled isolated counterexample and success on the fix when possible. Avoid tests tied to wording or private structure.

Make one reversible change at a time. Prefer deletion or reuse where supported. Compare before and after on normal, boundary and failure cases, including output formats, exit status and side effects. Run affected checks and required project tests on the final state. If behavior differs unexpectedly, isolate the cause and withhold the change without disturbing concurrent work.

Report coverage, history window and gaps. Rank findings by impact and confidence with locations, reachability evidence, counterevidence, proposed action and verification needed. Distinguish safe candidates, uncertain cases and intentional retention. Include actual checks, unresolved regressions and rollback for applied edits. Report size changes only as secondary evidence.
