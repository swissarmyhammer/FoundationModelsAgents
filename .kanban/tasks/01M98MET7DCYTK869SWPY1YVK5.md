---
assignees:
- claude-code
depends_on:
- 01M98MEJ0V7JCW47JXE88D0530
- 01M98MEN9NGQGN7AV5ZZ7MWCSV
position_column: todo
position_ordinal: '8e80'
title: S7 Remove the schedule parts from the agents tool and endpoint, with the correctives
---
From the design card 01M98GH6T7Y2SSYXH546E1SVBP (point d of the design). Remove the 8 schedule operations (Tool/AgentsToolScheduleOperations.swift), AgentsToolScheduleText, the schedule guides, scheduleWriteOps, the schedule part of AgentsAliases, and Query.schedules/schedule/scheduleCursor, Subscription.scheduleChanges, Mutation.addSchedule/updateSchedule/removeSchedule from `agents`. `agents` answers an op with the noun `schedule`, and `schedule agent`, with the corrective "use the tool schedules". Then a card for ACPAgent (host scheduler, firing seam, tool list, config key, remove ScheduleFileStore; each old schedules.json is logged one time and ends).

## Acceptance Criteria
- [ ] `agents` has no schedule operation or field; the corrective is tested.
- [ ] The agents conformance test passes.
- [ ] Each new test is proved red, then green.

#schedule