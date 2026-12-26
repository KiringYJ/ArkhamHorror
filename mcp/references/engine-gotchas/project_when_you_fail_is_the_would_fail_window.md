---
title: project_when_you_fail_is_the_would_fail_window
description: "When you fail a skill test" is WouldHaveSkillTestResult #when, which opens before the result is applied — the after-result window is too late to cancel anything
---

A card that reads "[reaction] When you fail a skill test: cancel all effects of
the failed test" wants

```haskell
WouldHaveSkillTestResult #when You AnySkillTest (FailureResult AnyValue)
```

which is raised at `Window.WouldFailSkillTest` -- *before* the result is
applied, which is the only place a cancel still bites. Ancient Ankh reaches the
same window to change how much a test failed by.

`SkillTestResult #after` is the wrong window for this: by then the failure has
been applied and `CancelEffects` has already been read.

Getting that wrong leads somewhere worse than nothing. The other way in is a
handler on the `Will (FailedSkillTest ...)` the runner announces while the
table is still looking at the Apply Results button, and it *works* -- but the
runner re-announces that message as the failure resolves, so the ability is
offered again after each use. A fresh offer can bypass `GroupLimit` or `PlayerLimit`
because both compare whole `Ability` records.

A `fast` ability created for a handler is also available to the player.
Restrict it with `DuringSkillTest SkillTestWasFailed` or implement the printed
reaction directly.
