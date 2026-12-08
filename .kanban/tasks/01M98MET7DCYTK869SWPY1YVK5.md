---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9a8jh97g2mxzn06z5a2k3x2
  text: '2026-12-08, built LOCAL, NOT pushed: dc9c8b4, b683d3e, 2c5a256, 5982eb3. Full run 1502 tests pass; IntegrationTests builds; review 0 findings (1 of 14 tasks failed; the "no file" notes are for deleted files). HELD: a push breaks ACPAgent''s ScheduledAgentEndToEndTests (they send `schedule agent` through the agents tool) and gives ACPAgent deprecation warnings; asked the coordinator to push now or hold until ACPAgent''s host card. Later removal card (after ACPAgent moves): all deprecated symbols (AgentScheduledTask, AgentScheduleRequest, AgentScheduleStore, AgentScheduleWorkSite, AgentRunner.schedule/scheduledTask/scheduledTasks/cancelSchedule/pauseSchedule/resumeSchedule/useScheduleStore/restoreSchedules), AgentScheduler, AgentRunnerReference, AgentScheduleFiring, AgentRunner.scheduler/startFiring, AgentFiringStart, the scheduler calls in stop/cancelRuns/cancelActiveRuns, rename AgentScheduleDirectory and AgentRegistry.schedules, the old log messages, AgentSchedulerTests/AgentScheduleStoreTests, the @diagnose attributes; move ULID(writtenAs:) to another file; decide AgentScheduleReader/Normalization/Normalizing/ModelScheduleNormalizer.'
  timestamp: 2026-12-08T07:23:32.007370+00:00
- actor: claude-code
  id: 01m9anv1ekw4vcz7x1n9tj1f11
  text: '2026-12-08, coordinator 15-minute rule: these decisions are taken as built: `add schedule` keeps `layer` (Extras to add the layer/diagnostics columns); a writer id with a `.` part or an empty part is refused; lane E''s empty-frontmatter rule stays; emptyTrash input is optional; endpoint version stays "2"; the @diagnose attributes go with the removal card 01M9ANP13X. The push of S7 + removal STILL WAITS for the coordinator''s go, because it breaks ACPAgent main (ScheduledAgentEndToEndTests).'
  timestamp: 2026-12-08T11:15:22.195547+00:00
depends_on:
- 01M98MEJ0V7JCW47JXE88D0530
- 01M98MEN9NGQGN7AV5ZZ7MWCSV
position_column: done
position_ordinal: ffc980
title: S7 Remove the schedule parts from the agents tool and endpoint, with the correctives
---
From the design card 01M98GH6T7Y2SSYXH546E1SVBP (point d of the design). Remove the 8 schedule operations (Tool/AgentsToolScheduleOperations.swift), AgentsToolScheduleText, the schedule guides, scheduleWriteOps, the schedule part of AgentsAliases, and Query.schedules/schedule/scheduleCursor, Subscription.scheduleChanges, Mutation.addSchedule/updateSchedule/removeSchedule from `agents`. `agents` answers an op with the noun `schedule`, and `schedule agent`, with the corrective "use the tool schedules". Then a card for ACPAgent (host scheduler, firing seam, tool list, config key, remove ScheduleFileStore; each old schedules.json is logged one time and ends).

## Acceptance Criteria
- [ ] `agents` has no schedule operation or field; the corrective is tested.
- [ ] The agents conformance test passes.
- [ ] Each new test is proved red, then green.

#schedule