---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m992k9wq92aggpexxeb5egrq
  text: 'Pins of the run that hung (ACPAgent branch wip/step-3, 236ba7ed and after): Agents 78a09b4, Extras fa272f1, registry d00b50a, Router 48d6c00d, Multitool d36bf526, Rules d8053fe, Skills 416f233, Marketplaces edc3ea3, Kanban b81a84f, ACP f7fc2aa, swift-sdk a8a0126, FolderWatch d221fb6. On ACPAgent main (Agents b60bdf1) the test passes: the change is in Agents b60bdf1..78a09b4, or in how ACPAgent calls it after the move (or in Router).'
  timestamp: 2026-12-07T20:19:51.319063+00:00
- actor: claude-code
  id: 01m992kw9fdx3ja11kxh3wnyr2
  text: 'First read (no build): `AgentRunner.restoreChild` did not change between b60bdf1 and 78a09b4. The only change of AgentRunner.swift in that range is 3ab67a6 (the limit of concurrent runs and of kept records is gone; it adds no wait). The waits inside restoreChild are `withSetup` (no wait of its own) and `AgentRun.restore` (the restore of the session through the Router). The Router pin also differs between ACPAgent main and wip/step-3 (Router 48d6c00d there). Next: the sample of ACPAgent, to see the frame below restoreChild; then the ACPAgent test and the gate test here.'
  timestamp: 2026-12-07T20:20:10.159871+00:00
- actor: claude-code
  id: 01m993nnxhyz8aafr69nayn1eq
  text: |-
    2026-12-07, the sample of ACPAgent (file on this Mac: /private/tmp/claude-501/-Users-wballard-github-swissarmyhammer-FoundationModelsACPAgent/a4ce37e4-990f-4ffa-a278-97527ed786e6/scratchpad/s3full.hang.txt, task dump near line 163100): two tasks, each the driver of a restored child, wait in `AgentRun.conclude` on the `resultMail` closure of `restoreChild` (resume function: that closure). The closure calls completeClaim, then mailCaller; for a caller that is not a run of the runner, they call the host closures claimCompletion and callerMail.
    Suspect: 5e61bfb (the only commit of b60bdf1..78a09b4 on that path): since it, a run whose end mark FAILED also mails its result (before, only a SUCCEEDED mark mailed; a SUSPENDED mark still mails nothing). Expected chain: in the fork case the end mark of the restored child fails (ACPAgent sessionEnding throws, not sessionSuspended), the mail path now runs, and a host closure (or the held session of the fork root) never resumes.
    Asked ACPAgent: run that test with Agents 4115bde and then 5e61bfb (other pins the same), and the sessionEndMarkFailed log record of the child (error type).
    Note: an Agents gate test alone cannot hang if the wait is inside ACPAgent's closures; the gate test here must show the Agents part: "a restored child whose end mark fails mails its host caller" (the contract of 5e61bfb), and, if the wait is in Agents (the held session of a caller run), that wait.
  timestamp: 2026-12-07T20:38:37.745215+00:00
- actor: claude-code
  id: 01m995meqrym4fbhge5hhh6xhz
  text: '2026-12-07, ACPAgent: the hang is also on Agents 40d556a (third full run; only open test aLauncherRestoreOfAForkRestoresTheChildOfTheFork; file .../a4ce37e4-990f-4ffa-a278-97527ed786e6/scratchpad/s3full3.hang.txt). 40d556a contains 5e61bfb, so this agrees with the suspect. ACPAgent runs the two checks now (4115bde, then 5e61bfb) and sends the sessionEndMarkFailed record.'
  timestamp: 2026-12-07T21:12:54.776407+00:00
- actor: claude-code
  id: 01m9960q2m900qycfd39wrybd9
  text: '2026-12-07: suspect 5e61bfb DISPROVED: the test hangs on Agents 4115bde too (ACPAgent, other step-3 pins). It passed on ACPAgent old main pins (Agents b60bdf10, Router e678ef3d, Multitool a95e3a06, Extras ef3ec29, registry 6514a953). The wait is in the resultMail closure of restoreChild with a succeeded mark too; it awaits only completeClaim (caller run: Router heldSession.completeClaimedRun; host caller: ACPAgent claimCompletion) and mailCaller (caller run: sync deliver; host caller: ACPAgent callerMail). Asked ACPAgent CHECK 1: log entry/return of its two closures in that test (one build, no pin change), to decide the side. CHECK 2 only if the Router: Router e678ef3d instead of 48d6c00d (12 commits: index reads 6fc7f396, 443f9d55, 32f508b4, e82be3df; no-limit queries 0c3416a7; markRead 70db1e65; compaction stops 4aabc005, 48d6c00d).'
  timestamp: 2026-12-07T21:19:36.532527+00:00
- actor: claude-code
  id: 01m996tar0x3qeqptfhbbwdp8f
  text: |-
    2026-12-07, ACPAgent CHECK 1: neither host closure (callerMail, claimCompletion of makeAgentRunHost, ACPAgent Agent/AgentRunLinks.swift, given at SessionSetup.swift:1213) was ever entered; the test hung again on step-3 pins. So the caller of the waiting restored child is a run of the runner: the wait is in Router `completeClaimedRun` (RoutedSessionActorClaimedRuns.swift:59 at Router 48d6c00d: awaits attachOutboxJournalIfNeeded and outbox.post) of the caller run's held session, or in the Agents path to it. CHECK 2 (Router e678ef3d) cannot build: Extras markRead requirement; every Router with markRead (70db1e65+) is after the compaction-stop and index-read commits. The actor list of the dump (s3full3.hang.txt ACTORS at line 574144) shows unknown class names; not usable.
    Next: gate test in Agents: Router fork (RouterSessionDirectory.fork, Directory/RouterSessionDirectoryLaunch.swift:362) of a session, the chain on the fork, a cut, a restore of the fork by its id as ACPAgent's AgentSessionLauncher.restoreSession(id:) does (asked ACPAgent for its file:line). It must hang or fail on today's code, with an event end (never a slot-blocking hang). Starts after the line-edit subagent (same working tree).
  timestamp: 2026-12-07T21:33:35.872753+00:00
- actor: claude-code
  id: 01m996tp86xk3wevqw26ecdw7x
  text: 'ACPAgent''s restore path of a fork (wip/step-3): AgentSessionLauncher.restoreSession(id:) (Agent/AgentSessionLauncher.swift:62) → RoutedACPAgent.restoreSessionForDirectory(id:) (:125) → restoreColdRoot(...) (:137; "no client replays the session, so no restored run waits for a re-drive") → restoreNestedSessions(of:composition:) (Agent/SessionResumeNested.swift:44) → `runner.restoreInterrupted(of: rootId, caller: nil, directory: sessionDirectory)` (:49) with rootId = the fork''s ULID, caller nil, no claiming; then registerRestoredRun, restoreOpenCalls(of: report), restoreScheduledAgents(of:runner:workSite:sessionId:). The gate test must make the same calls: Router fork of the root, chain on the fork, cut, then restoreInterrupted(of: forkID, caller: nil, directory:) on a second runner, then the open-call restore (read ACPAgent restoreOpenCalls to see whether it resumes the runs).'
  timestamp: 2026-12-07T21:33:47.654209+00:00
- actor: claude-code
  id: 01m998ebjt27rk86yqy8hjk6w6
  text: |-
    2026-12-07, new read of the ACPAgent dump s3full3.hang.txt (task tree at line 2087+): the task of the open test is NOT in the test body. The test body returned; the wait is in the ClosesHarnesses trait: `HarnessRegistry.closeAll()` → `AgentClientHarness.close()` → `RoutedACPAgent.waitForTeardown(of:)` (Task 18133, near line 2228). That close is of a harness that the test did not close itself: the FIRST (killed) agent of the recording (the test closes only the second fixture). waitForTeardown awaits the teardown task of `bind(connection:)`, which awaits `AgentSideConnection.closed`; `closed` waits for each inbound handler to end, so the open `session/prompt` handler on the FORK in the first agent (its `agents` call waits inline on the ManualRunClock) does not end after the close of the connection.
    The 76 tasks stuck in the resultMail closure of restoreChild are all `startDriver` drivers (resumed runs). The launcher path of this test calls no resumeAll (restoreSessionForDirectory holds and releases the work, it never re-drives), and a held run that a close cancels concludes in `cancelHeldStart`, not in `startDriver` (0 cancelHeldStart frames in the dump). So those 76 drivers come from OTHER tests of the same process (a leak of re-driven runs, a separate matter), not from this test. Next: the gate test in Agents (fork chain, restoreInterrupted(of: forkID, caller: nil)), both the re-drive end and the ACPAgent close path (cancelRuns(caller: fork) then stop()).
  timestamp: 2026-12-07T22:02:00.666364+00:00
- actor: claude-code
  id: 01m998g0591bdpvrhd90dpmp76
  text: '2026-12-07, the dump s3full3.hang.txt, one step deeper: only ONE read loop waits in `Connection.waitForLiveInboundTasks()` (Task 277845, flags cancelled, near line 537140). The inbound task that it waits for is the work that a request handler deferred until after its response, and that work is not cancelled by `close()`: Task 278065 (and the same shape in Task 283177): `closure #2 in closure #1 in Connection.dispatchRequest` → `ResponseHooks.runAll(responseSucceeded:)` → `RoutedACPAgent.endTelemetryAfterPrompt(span:measurement:owner:connection:)` → `PromptStateOwner.waitForPromptEnd()` (a checked continuation; the task is not cancelled). So the chain of the hang is: the post-response hook of a `session/prompt` waits for the end of its prompt, the prompt never ends, so `AgentSideConnection.closed` never fires, so the teardown task of `bind(connection:)` never ends, so `waitForTeardown(of:)` in `AgentClientHarness.close()` (ClosesHarnesses trait, after the test body) waits for ever. No Agents frame is on this chain. To check in ACPAgent: which prompt is it (first agent, prompt on the FORK, killed with ManualRunClock), and why its PromptStateOwner gets no end in the fork case while it gets one in the non-fork case.'
  timestamp: 2026-12-07T22:02:54.505416+00:00
- actor: claude-code
  id: 01m998rdwxxdj8cw2gfxtzan3h
  text: '2026-12-07, lead from Router (via coordinator): Router 6fc7f396 had a defect, fixed in da6a96f0: a direct folder of a recording root named by a ULID counted as a root session also with NO index.md, so the lookup of a recorded fork by its id (listedEntry(of:) → summary(of:)) gave nil when a host folder had the fork''s id; ACPAgent keeps such a folder for a fork. Gate test: add a host folder named by the fork''s id with no index.md; run with the current Router (expected red) and Router da6a96f0 (expected green). Second question for Agents: a restore of an id that the directory does not find must FAIL with a named error, never wait; if it waits, that is a second defect (end + test).'
  timestamp: 2026-12-07T22:07:30.717882+00:00
- actor: claude-code
  id: 01m9997thcjxyw10akt0qdw06f
  text: |-
    2026-12-07, the gate tests in Agents (RestoreEndToEndTests, new `forkingRoot` option of cutChain: the root answers once, `router.sessionDirectory.fork(SessionForkRequest(... .lastCompletedTurn ...))`, the chain starts on the fork; the recording root of the second life is the folder that holds the folder of the SOURCE, because a fork records inside the folder of its source — a first try with the folder of the fork as the root found no children, a fault of the test):
    - `forkRestoreFinishesTheChain` (restoreInterrupted(of: forkID, caller: nil) + resumeAll + leaf finishes): GREEN on the Agents pin Router 70db1e65.
    - `forkRestoreThenCloseEndsEveryRun` (the ACPAgent launcher path: no resume, cancelRuns(caller: forkID), stop()): GREEN, every run cancelled.
    - `hostFolderOfAForkDoesNotHideItsChain` (the lead of the Router session: a host folder named by the fork id with no index.md in the recording root): GREEN on 70db1e65. Note: the Agents pin 70db1e65 does NOT contain 6fc7f396 (the defect); ACPAgent's pin 48d6c00d does. Running it now on 48d6c00d and da6a96f0 in an APFS clone of the package (the Package.resolved of this checkout stays unchanged).
  timestamp: 2026-12-07T22:15:55.180239+00:00
- actor: claude-code
  id: 01m999nabamdwq2f9w4nf6rcsd
  text: '2026-12-07, Router: a Router-only test of the case passes on da6a96f0 (0.17 s); with the old lookup (42f9b69a) only summary(of: forkID) gives nil, and the restore, the claim and completeClaimedRun pass with no wait. So the Router does not wait. If the Agents path (or ACPAgent restoreColdRoot) waits after such a nil, that wait needs an end. ACPAgent runs its hanging test with Router da6a96f0 now.'
  timestamp: 2026-12-07T22:23:17.354660+00:00
- actor: claude-code
  id: 01m999vfmy85tttzd3fkvj8vxc
  text: |-
    2026-12-07, results by Router pin (gate test `hostFolderOfAForkDoesNotHideItsChain`, which now also checks `cut.directory.summary(of: forkID)?.kind == .fork`, the first lookup of ACPAgent `restoreSessionForDirectory(id:)`):
    - Router 70db1e65 (the Agents pin, before 6fc7f396): GREEN.
    - Router 48d6c00d (ACPAgent's pin, has 6fc7f396): RED, only `summary?.kind == .fork` fails (summary nil). restoreInterrupted(of: forkID) still restores all 3 runs; resumeAll finishes them; no wait.
    - Router da6a96f0: GREEN.
    (48d6c00d and da6a96f0 ran in an APFS clone of the package with only its Package.resolved changed; this checkout's Package.resolved is unchanged.)
    The Agents restore path (restoreInterrupted, restoreChild, selectedChildren, RestoreSource, claims) never calls `summary(of:)` or a lookup of a session by id: recordedChildren / runStatuses / firstPrompt only. A held run (holdStart with no resume) waits for nothing: finalState gives its state at once with no driver, and cancel/stop end it in cancelHeldStart (proved by `forkRestoreThenCloseEndsEveryRun`). New guard tests, green at once (no defect in Agents): `RestoreRunTests.unrecordedSessionIsRefused` (restore of an unrecorded child throws sessionRestoreFailed) and `restoreInterruptedOfUnrecordedSessionRestoresNothing` (empty report).
    Explanation of the ACPAgent hang that fits the facts: with 6fc7f396, `summary(of: forkID)` is nil, so `restoreSessionForDirectory` throws unknownSession; the throw leaves the test body before `await fixture.close()` of the second agent; then the ClosesHarnesses trait closes the harnesses and waits for ever in `waitForTeardown` (post-response hook `endTelemetryAfterPrompt` → `PromptStateOwner.waitForPromptEnd()`). The second defect (a close that waits for ever after a throw) is in ACPAgent's harness/teardown, not in Agents.
    Commits (local, not pushed): 04b1f74 (fork gate tests), 6625872 (no-wait tests). Sent the test name, file, command and results to foundationmodelsrouter-80.
  timestamp: 2026-12-07T22:26:39.390909+00:00
- actor: claude-code
  id: 01m999xt1dj4ts9j1gnn5xvr4v
  text: |-
    ### implement — changed
    - evidence: Tests/FoundationModelsAgentsTests/RestoreEndToEndTests.swift, Tests/FoundationModelsAgentsTests/RestoreRunTests.swift (commits 04b1f74, 6625872, local). Full suite `/tmp/sah-build swift test`: 1357 tests in 152 suites passed, 2 known issues (the existing list), 1 build-system warning that is not from this change (`missing creator for mutated node` of the mlx-swift_Cmlx.bundle). No production change in Agents: no wait in the Agents restore path.
    - next: the fix is the Router pin in ACPAgent (da6a96f0 or later), and in ACPAgent a test close that cannot wait for ever after a throw in the test body (the post-response hook `endTelemetryAfterPrompt` → `PromptStateOwner.waitForPromptEnd()`). Card stays in doing.
  timestamp: 2026-12-07T22:27:55.565024+00:00
- actor: claude-code
  id: 01m999zgcsgmvpq867qdx67rp3
  text: '2026-12-07, closed on the Agents side. Gate test hostFolderOfAForkDoesNotHideItsChain: red on Router 48d6c00d, green on da6a96f0 and 70db1e65; only summary(of: forkID) fails; Agents restores and finishes the chain. Agents never waits on an id that is not found (tests: unrecordedSessionIsRefused, restoreInterruptedOfUnrecordedSessionRestoresNothing). Cause of ACPAgent''s hang: its ClosesHarnesses trait close waits for ever on PromptStateOwner.waitForPromptEnd() after restoreSessionForDirectory throws unknownSession (Router defect 6fc7f396) and skips fixture.close(). Fixes are in Router (da6a96f0) and ACPAgent (move to it; give the close an end). Commits 04b1f74, 6625872; review clean. A separate leak (76 drivers of re-driven runs of other ACPAgent tests stuck in the resultMail closure) is card 01M99?? (see the next card).'
  timestamp: 2026-12-07T22:28:51.225961+00:00
position_column: done
position_ordinal: ffbb80
title: Restore of a fork hangs in AgentRunner.restoreChild (ACPAgent aLauncherRestoreOfAForkRestoresTheChildOfTheFork)
---
From the coordinator (2026-12-07). In ACPAgent step 3 (its suite on Agents 78a09b4), `ResumeNestedSessionsTests.aLauncherRestoreOfAForkRestoresTheChildOfTheFork` (Tests/FoundationModelsACPAgentTests/ResumeNestedSessionsTests.swift in FoundationModelsACPAgent) HANGS in both full runs; the sample shows the wait in `AgentRunner.restoreChild`. Two of two: deterministic. ACPAgent checks it on Agents 67d4183 first and sends the sample and the open tests.

Possible relation: the closed restore card 01M974KCEZ96XESQH2STXJB9HE (cause not found; six gate orders tested; none had a fork between the parent and the child).

Work after the S3 push:
1. Read the ACPAgent test; say which order of events it makes that the six gate orders do not (a fork between the parent and the child).
2. Write the same case as a gate test in Agents: it must hang or fail on the code of today (a red step that cannot hang the build slot: end it on the end of a run, not a clock; take a sample if a run hangs).
3. If the cause is in ACPAgent's use of the API after the move, say exactly what changed (a call that must now be awaited, an id that changed).

## Acceptance Criteria
- [ ] The order of events is named, and a gate test in Agents shows it.
- [ ] The cause is fixed where it is (here or in ACPAgent), with red then green.

#bug