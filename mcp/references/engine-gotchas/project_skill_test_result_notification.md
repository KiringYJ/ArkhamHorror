---
title: project_skill_test_result_notification
description: Read the skill test result when NotifyResultAgain resolves.
---

An ST.7 result option can be built while `skillTestResult` is still `Unrun`.
For an additional resolution of a result, send `NotifyResultAgain target`.
The handler in `SkillTest/Runner.hs` reads the modified result at resolution
and sends the corresponding `PassedSkillTest` or `FailedSkillTest` message.
See `Homebrew/AgesUnwound/Scenarios/Unstuck.hs` for an example.

This repeats the notification only. A card that listens to the
`SkillTestResult #after` window will not receive another window this way.
