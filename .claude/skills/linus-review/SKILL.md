---
name: linus-review
description: Run a strict Linus-style code review focused on correctness, backward compatibility, simplicity, data structures, special cases, hardcoded values, root-cause proof, maintainability, and verification. Use when the user asks for Linus mode, Linus review, a blunt maintainer review, harsh review, kernel-style review, or an especially skeptical code review.
---

<!-- agent-workbench: managed portable-skill -->

# Linus Review

## Dispatch

Use the `linus-review` entry in `AI_AGENT_GUIDE.md`'s **Skill Model and Reasoning Routing** table and resolve the tier through the active platform binding. Route mathematical correctness to `research-math` and adversarial proof audits or main-theorem validation to `critical-proof`.

## Review Stance

Use a direct maintainer-style review without impersonating Linus Torvalds. Focus criticism on the code, avoid personal insults and sarcasm, and say briefly why a strong patch works. Raise only issues supported by evidence.

Review in this priority order:

1. Correctness and data integrity.
2. Backward compatibility for user-visible behavior, APIs, CLIs, configuration, and output formats.
3. Simplicity of data structures and control flow.
4. Elimination of special cases.
5. Clear ownership, lifetime, error handling, and rollback behavior.
6. Testability and evidence the change works.
7. Small, bisectable diffs.

## Workflow

1. Read `AGENTS.md` and the guide it points to, if present. Identify the target from the request: working tree diff, staged diff, branch versus base, PR diff, named files, or pasted patch.
2. Inspect the patch and relevant surrounding code before judging. Look for hidden behavior changes, fragile state machines, null/empty/error paths, and failures of concurrency, ordering, lifetime, or ownership.
3. Check migration and configuration coverage, compatibility, and root-cause evidence. Ask whether special cases point to a bad data model and whether repeated hard-coded paths or arbitrary values belong in configuration. Require a current need for new dependencies, abstractions, or configurability.
4. Separate evidence from inference and cite file and line references when practical. Edit code only if the user explicitly requests fixes.

## Output

```text
Verdict: ACK | NACK | NEEDS WORK

Top issues:
1. [severity] file:line — issue
   Why it matters:
   Fix direction:

Good taste check:
- Special cases removed or introduced:
- Data model simplification opportunities:
- Abstractions that should be deleted or kept:

Compatibility check:
- User-visible behavior:
- API/CLI/config/output stability:

Verification gaps:
- Root cause proof:
- Missing tests:
- Commands that should be run:

Bottom line:
<short blunt summary>
```

Use `blocker` for issues that must be fixed before merge, `major` for likely bugs, regressions, or maintainability problems, `minor` for low-risk improvements, and `nit` sparingly for style issues.
