---
name: knowledge-audit
description: Audit repository knowledge for stale, conflicting, duplicated or missing claims and opportunities for executable enforcement. Use for documentation, specifications, comments, workflows or agent instruction reviews and controlled instruction ablation. Use sync-agent-workbench for installation drift.
---

<!-- agent-workbench: managed portable-skill -->

# Knowledge Audit

## Dispatch

Use the `knowledge-audit` entry in `AI_AGENT_GUIDE.md`'s **Skill Model and Reasoning Routing** table and the active platform binding. Separate routine inventory from judgments about authority, behavior or mathematical validity.

## Select scope and mode

Interpret options as request shorthand. Default to `--scope all` within the requested paths. Narrow to `instructions`, `documentation`, `comments`, `specifications`, `workflows` or a named domain when requested. Follow cross-references outside the selection only as needed to verify it.

- `audit` (default) is read-only. Inspect existing evidence and report in chat. Skip writes, autofixes, side-effecting commands and experiments.
- `enforce` adds authorized checks or structural guarantees. Keep prose in place.
- `prune` consolidates or corrects supported candidates with existing coverage.
- `evaluate` tests a proposed change in isolation. For agent instructions read [Instruction ablation](references/instruction-ablation.md).
- `full` combines inventory, enforcement, evaluation and supported edits within existing authorization. Estimate runs and cost before experiments. Report blocked stages separately. An explicit read-only limit always wins.

## Trace claims

1. Record revision, local changes and inventory by path, size, audience and loading frequency where known. Include prose inside configuration, templates, code, issue markers, examples, runbooks, decisions and history. Distinguish generated copies, fixtures and translations from original sources. Separate measured reads from potential context cost.
2. Split material into independently verifiable facts, requirements, rationale, procedures and assumptions. Group equivalent claims by scope, version and audience. Trace each material finding to the owning source, consumers, enforcement and evidence with path and line or symbol. A current implementation may violate its specification. Flag unresolved authority conflicts.
3. Search in reverse from unusual constants, exceptions, tests and bug fixes for missing preconditions or rationale. Label inferred rules as hypotheses until confirmed. Distinguish historical truth from current advice.
4. Choose retain, correct, link, relocate, enforce, add or remove. Preserve authorization, safety, legal obligations, historical decisions and human explanations. Repetition may support independent discovery. Move narrowly relevant instructions off the default load path only if readers can still find them.

## Verify the decision

Prefer designs that exclude invalid states, then types or schemas, static checks, tests or automation where appropriate. For a replacement demonstrate rejection of a violating example and acceptance of valid cases before pruning covered text. Check whether the mechanism runs for every relevant consumer. Keep judgment and exceptions visible.

Check API examples against signatures, walk procedures from the reader's entry point, compare specifications to boundary behavior and route substantive proof claims for appropriate review. Edit owned sources and regenerate through the project's workflow. Preserve manual sections and verify links, parity and remaining explanations. Leave uncertain candidates intact.

Report coverage and omissions, prioritized findings with evidence, impact, confidence, disposition and the check needed to resolve each. Separate proposed from completed changes and verified outcomes from untested assumptions.
