<!-- agent-workbench: managed platform-binding -->

# Claude Code Agent Routing

This binding resolves the workload tiers in `AI_AGENT_GUIDE.md` (**Skill Model
and Reasoning Routing**) to Claude Code models, effort levels, and subagents.
Claude Code loads it from `.claude/rules/`; other runtimes ignore it.

## Tier binding

Use the exact model IDs in the project subagents. The full table requires
[Claude Code v2.1.321 or later](https://code.claude.com/docs/en/model-config#work-with-fable)
and access to the selected models.

| Tier | Model | Effort | Subagent |
| --- | --- | --- | --- |
| `peripheral` | `claude-haiku-5-5` | `low` | `tier-peripheral` |
| `technical` | `claude-sonnet-5-5` | `high` | `tier-technical` |
| `mixed` | `claude-fable-5-2` | `low` | `tier-mixed` |
| `research-math` | `claude-fable-5-2` | `medium` | `tier-research-math` |
| `critical-proof` | `claude-fable-5-2` | `high` | `tier-critical-proof` |

| Subagent | Invocation effort | When to use it |
| --- | --- | --- |
| `tier-critical-proof` | `max` | Start here for main-theorem validity, potentially fatal gaps, or comparable failure costs. Escalate here if a concrete proof obligation remains after `high`. |

## Pareto evidence

On 2026-12-12, 14 of 27 [Anthropic configurations](https://artificialanalysis.ai/providers/anthropic)
with complete Intelligence Index v5.0.2 data were non-dominated on higher
score, lower cost per task, and shorter time per task. Fable 5.2 low beats
Opus 5.5 high on all three measures. Fable high scores 61.87 at $9.08 and
15.34 minutes per task. Moving to xhigh adds 0.34 points for about 63% more
cost and time. Reserve max (64.77, $26.54, 42.11 minutes) for the cases above.
Use benchmark costs as relative estimates. Check actual usage, rework, and
proof-specific evidence separately.

## Dispatch

- Use the named tier subagent without a per-call `model`. That parameter takes
  an alias and can override the pinned model ID.
- For the override above, start the same non-fork subagent with `effort: max`.
  [Per-call effort](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level)
  persists on resume. Start a fresh child to return to the tier default.
- Check the actual model and effort in `/tasks` when available.
  `CLAUDE_CODE_EFFORT_LEVEL` overrides both requested and configured effort.
  `CLAUDE_CODE_SUBAGENT_MODEL_FORCE`, provider access and organization limits
  can also change the result. Report any mismatch or unverified setting.
  Follow the shared guide when the requested pair is unavailable.
- Preserve required specialist instructions and independent reviews. Use a
  named specialist's supported overrides only if they resolve to the intended
  pair. Give any child that skips project instructions a self-contained brief.
- Keep the main session unchanged and portable skill frontmatter free of
  model and effort settings. Explicit user choices take precedence.

## Claude skill assignments

Only the portable workbench skills in `AI_AGENT_GUIDE.md` have rows so far.
Classify other Claude Code skills (bundled, plugin, or claude.ai-synced) by the
substance of each stage and report them as unmapped until they have rows here.
