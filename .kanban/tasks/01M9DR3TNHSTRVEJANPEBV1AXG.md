---
assignees:
- claude-code
position_column: done
position_ordinal: ffe580
title: stop() waits for ever when a host claimCompletion or callerMail never returns
---
From card 01M999ZNYW (2026-12-09). AgentRun.conclude awaits resultMail, which awaits the host closures `environment.claimCompletion` and `environment.callerMail`. If one of them never returns, the driver never ends. `runner.stop()` then waits for ever too: `cancelRuns(forShutdown:)` waits for each `finalState()` (driver.value) and does not cancel the driver.

Work: a gate test with a host closure that does not return until its gate opens; `stop()` must end and the driver must end. Decide how: cancel the driver task at stop and document that the host closures must end at a cancel, or race the closure with the stop of the runner.

## Acceptance Criteria
- [ ] A gate test shows stop() ends when a host closure does not return.
- [ ] No driver stays after stop().

#bug