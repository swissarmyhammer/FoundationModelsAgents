---
assignees:
- claude-code
position_column: todo
position_ordinal: '9580'
title: 'Schedules: the runner follows a registry whose project layers change'
---
From the host (ACPAgent lane G, 2c93147f). The host opens and closes project folders. The registry must take `addProjectLayer(_:)` and `removeProjectLayer(_:)`, and the ScheduleRunner and the schedule catalog must see project schedules of each open project layer. A removed layer's schedules stop firing (state stays in the store). Tests: add a project layer with a schedule -> it is in states and fires; remove it -> it is gone from the next pass. #schedule