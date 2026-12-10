---
assignees:
- claude-code
position_column: todo
position_ordinal: a180
title: 'SchedulesGraph: its follow task holds the ScheduleRunner and its feed strongly until the cancel arrives'
---
Found during ^q72jb4m. `ScheduleGraph/SchedulesGraph.swift` `init(runner:machineName:)` starts `follow = Task { ... runner.changes ... registry.onReload ... runner.tick() ... feed.sync() }`. The task holds `runner`, `registry` and `feed` (which holds a SchedulesToolContext) strongly. `deinit` only cancels the task and does not await it, so a release of the endpoint does not release these at once.

The endpoint has the server scope, not the session scope, so the close of a session does not release it. ^q72jb4m did not change it.

Work: decide if a host needs an awaited stop of this endpoint, or only weak captures in the task. Add a test that shows the release with weak references and no sleep, red then green. #bug