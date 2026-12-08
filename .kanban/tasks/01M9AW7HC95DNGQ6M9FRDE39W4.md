---
assignees:
- claude-code
position_column: todo
position_ordinal: a380
title: addSchedule from a model gives notify and folder of the model's session by default
---
Coordinator decision 2026-12-08: the tool operation `add schedule` goes at step 5, so its defaults must not be lost. When a MODEL calls addSchedule through `graphql` (ToolContext.current is set; Multitool confirmed it reaches the resolver), the schedules resolver gives `notify` = the session of the model and `folder` = the folder of that session by default (for a user-layer schedule), as the tool does (SchedulesToolContext sessionFolder / the session default). A call of the app or the tunnel (no ToolContext) gets no default, as today. A value in the input wins. Check what ToolContext gives for the folder of the session (working directory?) and use the same source as the tool. Tests: model call -> notify and folder default; no ToolContext -> none; stated input wins. Additive, so it can come before step 3. #schedule