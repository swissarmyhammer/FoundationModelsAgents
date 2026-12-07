---
assignees:
- claude-code
depends_on:
- 01M98ME3MR4FFNRZX88FN2HZ5E
position_column: todo
position_ordinal: 8a80
title: S3 Schedule state store for each machine, and one scheduler for each process
---
From the design card 01M98GH6T7Y2SSYXH546E1SVBP. A store protocol of the host keeps the state of each schedule on each machine (state, endReason, nextFiring, lastFiring, lastResult, liveRunId, runCount, skippedCount, missedCount): a record of what occurred, not a cache. ONE scheduler for each process over the catalog of S1 replaces the scheduler of each session. Only the machine of the `machine` field fires a schedule. Watch and reload of the layers. At a restart, a firing that was due while the process was down runs one time; missedCount counts the gap. The clock is a seam (AgentScheduleClock); no test waits on a time.

## Acceptance Criteria
- [ ] One scheduler for each process fires the schedules of this machine only.
- [ ] Restart and missed firing are tested with the clock seam.
- [ ] Each new test is proved red, then green.

#schedule