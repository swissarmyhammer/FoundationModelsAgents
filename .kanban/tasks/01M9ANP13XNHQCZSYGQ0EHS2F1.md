---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9anw0xt5kfhbakbser4qyhh
  text: 'Research: AgentScheduleDirectory is used by the agents endpoint (AgentsGraphSchema reads the agent search of the first runner), not by the old scheduler only. Keep it; rename to AgentRunnerDirectory and AgentRegistry.schedules to runners; the directory keeps its own weak box, so AgentRunnerReference goes. AgentScheduleReader, AgentScheduleNormalization, AgentScheduleNormalizing and ModelScheduleNormalizer: only AgentScheduleReaderTests use them; the new path parses with AgentScheduleSpec.parse. Delete them with their tests. ULID(writtenAs:) is used by ScheduleDefinitionRules: move to its own file. AgentScheduleClock/SystemScheduleClock (in AgentScheduledTask.swift) are used by ScheduleRunner: move to their own file. Old-only log items: LogMessage.scheduleCreated/scheduleCancelled, LogMetadataKey.schedule/scheduleState. README.md also names the deleted symbols. IntegrationTests has no ScheduledAgentEndToEndTests.'
  timestamp: 2026-12-08T11:15:54.426408+00:00
- actor: claude-code
  id: 01m9avxzkgmbfwb3c4jrnkfpmf
  text: |-
    Implementation landed in commit 7715254 (not pushed). The directory moved: AgentScheduleDirectory is now Registry/AgentRunnerDirectory, and AgentRegistry.schedules is now runners. The directory keeps a private weak box, so AgentRunnerReference is gone. AgentRunner.stop() now removes the runner from the directory; before, AgentScheduler.stop() did this. AgentRunnerDirectoryTests pins it: RED without the removal, GREEN with it. AgentScheduleReader and its normalizers are removed with their tests. AgentScheduleClock, SystemScheduleClock and ULID(writtenAs:) moved to their own files. Also removed: LogMessage.scheduleCreated/scheduleCancelled and LogMetadataKey.schedule/scheduleState. RunningAnAgent.md and README also named the old path, so I updated them. No ScheduledAgentEndToEndTests exist anywhere, so that part of the card had nothing to change.

    ### implement — changed
    - evidence: 22 files in 7715254. `/tmp/sah-build swift test`: 1478 tests in 170 suites passed, 2 known issues. 0 source warnings. One build-system warning came from a dependency: "missing creator for mutated node" for the mlx-swift_Cmlx.bundle.
    - next: review
  timestamp: 2026-12-08T13:01:50.064986+00:00
depends_on:
- 01M98MET7DCYTK869SWPY1YVK5
position_column: done
position_ordinal: ffca80
title: Remove the old per-session scheduler (no old forms)
---
Coordinator decision 2026-12-08: remove the old path, keep no deprecated forms. Remove: AgentScheduledTask, AgentScheduleRequest, AgentScheduleStore, AgentScheduleWorkSite, AgentRunner.schedule/scheduledTask/scheduledTasks/cancelSchedule/pauseSchedule/resumeSchedule/useScheduleStore/restoreSchedules, AgentScheduler, AgentRunnerReference, AgentScheduleFiring, AgentRunner.scheduler/startFiring, AgentFiringStart, the scheduler calls in stop/cancelRuns/cancelActiveRuns, the old log messages, AgentSchedulerTests/AgentScheduleStoreTests, the @diagnose attributes; rename AgentScheduleDirectory and AgentRegistry.schedules if they stay; move ULID(writtenAs:) to another file; decide AgentScheduleReader/Normalization/Normalizing/ModelScheduleNormalizer. Host ScheduledAgentEndToEndTests then use the schedules tool. #schedule