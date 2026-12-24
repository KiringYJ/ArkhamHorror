---
trigger: always_on
---

<!-- agent-workbench: managed platform-binding -->

# Antigravity Agent Routing

Apply this rule only in Antigravity. Classify each stage using **Skill Model
and Reasoning Routing** in `AI_AGENT_GUIDE.md`. Explicit user choices take
precedence.

## Tier binding

| Tier | Model | Thinking level |
| --- | --- | --- |
| `peripheral` | `gemini-4-hydrogen` | `low` |
| `technical` | `gemini-4-neon` | `low` |
| `mixed` | `gemini-4-neon` | `medium` |
| `research-math` | `gemini-4-neon` | `high` |
| `critical-proof` | `gemini-4-neon` | `xhigh` |

Use Neon xhigh directly for main-theorem decisions and potentially fatal
gaps. Preserve independent reviews and verify mathematical claims separately.

## Dispatch

Use these pairs as preferences. Verify the effective model and thinking
level before claiming a match. [Antigravity subagents](https://antigravity.google/docs/subagents/)
use model tiers such as `inherit`, `flash`, or `pro`. A tier alone does not
establish either value. This rule does not change the [model selector](https://antigravity.google/docs/models/).

Keep the active parent and project settings unchanged. If a pair is unavailable
or cannot be verified, follow the shared guide's fallback and report the
requested and observed settings separately. Mark unknown settings explicitly.
A missing required independent reviewer still blocks completion.

## Pareto evidence

On 2026-12-12, eight of 17 distinct [Gemini configurations](https://artificialanalysis.ai/providers/google)
with complete Intelligence Index v5.0.2 data were non-dominated on higher
score, lower cost per task, and shorter time per task. For duplicate
endpoints, use AI Studio. Neon medium gains 3.92 points over Hydrogen high
for 1.7% more cost and 9% less time. Neon xhigh beats Carbon high on all
three measures. Check actual usage and verified outcomes separately.

See the model guides for [Hydrogen](https://aistudio.google.com/docs/models/gemini-4-hydrogen)
and [Neon](https://aistudio.google.com/docs/models/gemini-4-neon).
