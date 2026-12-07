---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m990wg7248x5gngwqzbf4s76
  text: |-
    Research and work log (2026-12-07).
    - Reuse, no copy: AgentScheduleSpec (next(after:anchor:timeZone:), firingCount(after:through:anchor:timeZone:)), AgentScheduleClock / SystemScheduleClock, the missed-firing rule (one run, missedCount = the other firings of the gap), the serial-step pattern and the rearm of the old AgentScheduler. The old session scheduler is not changed.
    - maximumWait: kept at 60 s with its reason (the system clock waits on the continuous clock, which does not see a change of the system time; the timer reads the time again each minute). Now named from AgentScheduleSpec.shortestInterval.
    - AgentCatalogBroadcaster became the generic AsyncBroadcaster<Value> (no behavior change), so ScheduleRunner.changes uses it.
    - onReload publishes AgentCatalog, not the schedule catalog. The publish is under the lock of the swap, so the runner reads registry.scheduleCatalog() at each pass, and the follow of onReload only makes a pass. Thus a test does reload() + tick() with no wait.
    - What did not work: a mutation red run (frozen catalog) HUNG in "a reload gives the change of the added schedule": that test awaits the next value of `changes`, and the mutation never publishes it. Sample saved: /private/tmp/claude-501/-Users-wballard-github-swissarmyhammer-FoundationModelsAgents/9dcad082-d273-4437-a895-2606050754e3/scratchpad/mutation-hang-47237.sample.txt; only my own test process 47237 was ended. The stub red of that test did not hang (the stub stream was finished). Risk: a later regression of the follow hangs that test instead of failing it.
  timestamp: 2026-12-07T19:49:55.554948+00:00
- actor: claude-code
  id: 01m990xh6mnv80md2x4vcra88k
  text: |-
    Implementation landed on local main (NOT pushed): 55723fc refactor(registry) generic AsyncBroadcaster, 3c9f063 feat(schedule) ScheduleRecord + ScheduleState + ScheduleEnd count, 38e7120 feat(schedule) ScheduleRunner + seams, 9a48b5b docs(schedule).
    - Public API: ScheduleRunner (actor; init(registry:machine:store:starter:clock:), start(), stop(), state(of:), states(), changes: AsyncStream<ChangedIDs>), ScheduleRecord (stored, Codable), ScheduleState (+Status; derived), ScheduleStateStore (load/save), ScheduleFiringStarter (start(_:firing:)), ScheduleFiringStart (started/failed), ScheduleFiringRun (id, result). Internal: ScheduleEnd.countReached/.noNextFiring, ScheduleEnd.of(_:record:), ScheduleEnd.reason(in:), ScheduleRecord.nextFiring(of:), ScheduleRunner.tick(), AsyncBroadcaster<Value>, AgentsTelemetry.LogMessage.scheduleRecordNotSaved.
    - Stored vs derived: stored = id, created, lastFiring, lastResult, liveRunID, runCount, skippedCount, missedCount, pausedAt, resumedAt. Derived = state, endReason, nextFiring.
    - TDD: ScheduleStateTests 7 tests (13 cases): 9 red against a stub; 3 nil-end rows and "a paused schedule has no next firing" passed on the stub (they test absence). ScheduleRunnerTests 24: 19 red against a stub; 4 absence tests (other machine, no machine, off, removed) were red under a mutation (all definitions, end check only, frozen catalog); states() red against a stub that gave []. All green.
    - Full run: `/tmp/sah-build swift test`: 1331 tests in 151 suites passed, 2 known issues (KnownProblemTests, intended), no warnings from the package sources.
    - Decisions to confirm: (1) no `machine` = fires on no machine; (2) key = id only (a project copy that hides a user copy shares one record); (3) the runner never deletes a record (a removed or not-local schedule keeps it, marked paused; deletion comes with S5 remove); (4) two new stored fields pausedAt/resumedAt: a resumed schedule, or one that moved back to this machine, does not run the firings of the pause (the rule of the old resume); (5) until in the runner = ended when the next firing is later than until, thus a firing that was missed before until still fires one time at the start; (6) a one-time schedule first seen after its time is ended and never fires; (7) lastFiring = the time of the pass, for started, skipped and failed firings; a failed start counts in runCount (as the old scheduler); (8) a store save failure is logged and the runner goes on; (9) the writer still cannot refuse enable on a count end (it has no record; S5 passes it); (10) stop(): a run that works goes on, its result is not recorded; the next start clears the live run; (11) no firing telemetry yet (only the save failure is logged).
    ### implement — changed
    - evidence: 4 commits; files Schedule/{ScheduleRecord,ScheduleState,ScheduleStateStore,ScheduleFiringStarter,ScheduleRunner,ScheduleEnd,ScheduleWriterError}.swift, Registry/{AsyncBroadcaster (renamed),AgentRegistry+Reload}.swift, Telemetry/AgentsTelemetry.swift, docc LoadingTheCatalog.md + FoundationModelsAgents.md, Tests ScheduleStateTests, ScheduleRunnerTests, Support/{InMemoryScheduleStateStore,RecordingFiringStarter,ManualScheduleClock,ScheduleFixture}. 1331 passed.
    - next: /review
  timestamp: 2026-12-07T19:50:29.332863+00:00
- actor: claude-code
  id: 01m9910d3ex4te6bg083r7gbkh
  text: '2026-12-07, coordinator decisions on S3: 1 yes (no machine fires on no Mac; the state gives the reason in words; S5 shows it; add schedule from a session gives machine). 2, 4, 6, 7, 8, 9 accepted. 3 yes (the runner never deletes a record; remove schedule does). 5 yes, the runner wins; the writer''s file-only text says "ended by the file; the runner decides". 10 accepted if the record says that a run was live at the stop and its result was not recorded. 11: firing logs now in S3, one line each for start, skip, miss, end, with schedule id, firing number, reason; no prompt and no result text. Also: one test that could hang gets an event end.'
  timestamp: 2026-12-07T19:52:03.438547+00:00
- actor: claude-code
  id: 01m992f9665e2mfzph5727gh9s
  text: |-
    Coordinator changes done on local main (NOT pushed), trailer session_01Qu9kHbKgvsHLxUPLxp1Qtq:
    - fa33913 fix: the runner follows the reloads through a stream it owns (internal AgentRegistry.followReloads(into:), AsyncBroadcaster.subscribe(_:)); the build puts its catalog in that stream inside reload(). stop() finishes the stream and makes the passes of the catalogs in it. The follow test reads `changes` until stop() ends it. Red with the frozen-catalog mutation: failed in 0.015 s, no hang. Then green.
    - b945278 A: a schedule with no machine has state `unassigned` and machineReason "No machine is set, thus no Mac fires it. To fire it on this Mac, edit the schedule and set 'machine' to '<id>'." Red (nil), then green.
    - 0661480 docs: the machine id is an opaque id that the host gives (a hash of the hardware id of the Mac), never a computer name or a plain hardware id; the computer name is a display name only. In ScheduleDefinition.machine, ScheduleRunner.machine and init, and LoadingTheCatalog.md.
    - 5408209 B: the writer corrective says "its file shows that it has ended, because ... The scheduler of each Mac decides the end from its own record of the schedule." The runner has its own until end, ScheduleEnd.untilReached: "its next firing is later than its 'until' time X". 3 tests red, then green.
    - 53c6e59 C: stop() saves, for each live run, lastResult "No result: the process stopped while the run of firing N worked, thus its result was not recorded." start() clears the live run and keeps that text, and also writes it when the last process ended with no stop. 3 tests red; "start clears the live run" passed at once (the behavior already existed), and it now pins that behavior.
    - 18b9e60 D: log records scheduleFired (with runID), scheduleStartFailed (with scheduleFailure), scheduleSkipped, scheduleMissed, scheduleEnded. Each has scheduleID, scheduleFiring and the new key scheduleReason. ScheduleRunnerLogTests: 6 tests, all red (no records), then green. A TelemetryCapture forbids the prompt and the result in each record.
    Full run: `/tmp/sah-build swift test`: 1344 tests in 152 suites passed, 2 known issues (intended), no warnings from the package sources.
    ### implement — changed
    - evidence: fa33913, b945278, 0661480, 5408209, 53c6e59, 18b9e60; 1344 passed
    - next: /review
  timestamp: 2026-12-07T20:17:39.526796+00:00
- actor: claude-code
  id: 01m992pnmbt7w8vbq9vekskey3
  text: |-
    11b835f (local main, not pushed): the machineReason of an unassigned schedule is now "No machine is set, thus no Mac fires it. To fire it on this Mac, call edit schedule with this id and machine: \"this\"." The text never shows the id of a Mac. ScheduleState.init(unassigned:) no longer takes the machine. The test was red with the old text, then green. Filtered run `--filter "Schedule|DocumentationTests|DocsTests"`: 237 tests in 21 suites passed. LoadingTheCatalog.md is updated to match.
    ### implement — changed
    - evidence: 11b835f; 237 schedule and docs tests passed
    - next: /review
  timestamp: 2026-12-07T20:21:41.643905+00:00
- actor: claude-code
  id: 01m992zcp4grrzm9xyh1wms00q
  text: |-
    Review finding fixed in 304c58c (local main, not pushed): ScheduleEnd.swift `of(_:record:)` repeated the one-time end check of `of(schedule:until:at:)`. Now one private `ScheduleEnd.oneTimeEnd(of:at:)` does that check. The file check gives it the current time. The record check gives it the new `ScheduleRecord.firingBase`, which `nextFiring(of:)` uses too. For a one-time schedule, next(after: base) is nil exactly when time <= base, thus behavior does not change. The until checks stay different (untilPassed vs untilReached). Filtered `--filter Schedule`: 219 tests in 19 suites passed. Full `/tmp/sah-build swift test`: 1344 tests in 152 suites passed, 2 known issues (intended), no warnings from the package sources.
    ### implement — changed
    - evidence: 304c58c; 1344 passed
    - next: /review
  timestamp: 2026-12-07T20:26:27.396661+00:00
depends_on:
- 01M98ME3MR4FFNRZX88FN2HZ5E
position_column: done
position_ordinal: ffb980
title: S3 Schedule state store for each machine, and one scheduler for each process
---
From the design card 01M98GH6T7Y2SSYXH546E1SVBP. A store protocol of the host keeps the state of each schedule on each machine (state, endReason, nextFiring, lastFiring, lastResult, liveRunId, runCount, skippedCount, missedCount): a record of what occurred, not a cache. ONE scheduler for each process over the catalog of S1 replaces the scheduler of each session. Only the machine of the `machine` field fires a schedule. Watch and reload of the layers. At a restart, a firing that was due while the process was down runs one time; missedCount counts the gap. The clock is a seam (AgentScheduleClock); no test waits on a time.

## Acceptance Criteria
- [ ] One scheduler for each process fires the schedules of this machine only.
- [ ] Restart and missed firing are tested with the clock seam.
- [ ] Each new test is proved red, then green.

#schedule