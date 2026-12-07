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
position_column: todo
position_ordinal: '9280'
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