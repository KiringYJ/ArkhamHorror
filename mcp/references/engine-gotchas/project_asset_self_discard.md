---
title: project_asset_self_discard
description: An asset can discard itself despite CannotLeavePlay.
---

In `Asset/Runner.hs`, the `Discard` handler checks `isSource a source`.
An asset’s own ability counts as the asset itself. In that case the handler
skips both the permanent keyword check and the `CannotLeavePlay` modifier
check. They still apply to a discard from another source.
