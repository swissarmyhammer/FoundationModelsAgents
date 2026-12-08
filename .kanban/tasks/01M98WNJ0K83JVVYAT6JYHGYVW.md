---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bn44snr17mt9nn4h2dr93d
  text: |-
    2026-12-08, research (worktree agent-ad59a0ba9816c3759, origin/main 018d30b). No commit.

    Facts found:
    - The test waits on: cutChain `NestedRunTests.arrival(ofPromptContaining: leafKey)` (no end when the chain breaks before the leaf prompt), `callerRun.result()` and `report.restored[1].result()` (ends of runs), `directory.runStatuses` (disk read, no wait).
    - One local run of the old code (`/tmp/sah-build swift test --filter aFailedMarkStillGivesTheResult`): passed in 1.454 s. No hang, thus no sample.
    - One order experiment (temporary test, removed): first life ends fully (leaf, middle, caller finalState) after the restore and before `resumeAll()`: passed in 0.253 s.
    - No remote log of the failed run exists (/tmp/sah-remote-log.* on m5u1 and m3u1 has no line of this test).
    - Code read, no lost wake-up found: AgentRun.conclude (mark, resultMail, afterResultMail, end, childDidEnd); AgentRunner.restoreChild resultMail (completeClaim on openRuns[caller].heldSession, then mailCaller -> deliver); the idle rule (acceptedMessagesIfIdle reads sessionHasWork before children; the follower and the `.childEnded` signal cannot both miss); Router completeClaimedRun (lease handoff, no idle gap). The failed mark only changes the timing: no disk write before the result mail.
    - A real nondeterminism of ALL continuing cutChain tests: the first life is not stopped. After `leafGate.open()` the first-life chain runs at the same time as the second life, on the SAME Router and with the SAME session ids. `RouterSessionDirectory.register` of a restored session cancels the feeds of the first-life entry, and the close of a first-life session calls `sessionDirectory?.unregister(id)` (RoutedSessionActorClosing.swift, close()), which removes the entry of the RESTORED session with that id. Both lives append to the same transcript.jsonl / journal files. Also cutChain can return while the first-life caller or middle is still in its first answer (it waits only for the leaf at its gate), thus the restore reads files that the first life still writes. I could not show that any of these makes a hang.

    Not done: the cause is not proven, thus no fix, no red, and the time limit stays. To remove the limit without a proven cause would change a 60 s failure into a full-run hang.

    Proposal for the next step (needs a decision): (1) make the cut a real stop: the first-life leaf waits on a first-life-only gate (`.waitInFirstLife`) that the test never opens, so the first life does not run beside the second life; (2) bound the cutChain arrival by the first runSettled of the root session (`NestedRunTests.firstSettlement`); (3) wait until the first-life caller and middle reach `waitingForChildren` (`NestedRunTests.waitUntil`, bounded by the end of the run) before the restore.

    ### implement — stuck
    - evidence: no files changed; local old-code run passed 1.454 s; order experiment passed 0.253 s; no remote log of the failure.
    - next: a person decides: give a log or a sample of the hang, or approve the proposal above.
  timestamp: 2026-12-08T20:22:06.389389+00:00
- actor: claude-code
  id: 01m9bn62s3mfgtn9e09h8ssch3
  text: '2026-12-08, the lane found NO cause by reading or by one local run (it passed in 1.454 s); there is no remote log of the 60-second failure. One REAL disorder: in each continuing cutChain test the first life is never stopped and runs beside the restored life with the same session ids. A first-life close calls sessionDirectory.unregister(id) (Router RoutedSessionActorClosing.close) and removes the RESTORED session''s directory entry, and both lives write the same transcript and journal files. APPROVED FIX: the cut is a real stop (a gate only the first life uses, never opened); the arrival wait ends at the root''s first runSettled; before the restore, wait until the first-life caller and middle wait for their children; then remove the time limit. A red test of the race first, if it can be deterministic; if the old close removes the new entry, that is a possible Router defect (unregister must check that the entry is the same session).'
  timestamp: 2026-12-08T20:23:09.859512+00:00
- actor: claude-code
  id: 01m9bnnazzx1012csx1fj32ab8
  text: |-
    2026-12-08, the coordinator approved the 3-part proposal. The first worktree was removed while idle; a new worktree with the same name and branch was made on origin/main b028b59.

    RED of the race (Router product defect, deterministic): test "the close of a first-life session after the restore keeps the restored session in the directory": cutChain(), restoreChain (the restored leaf registers in the same Router directory, same id; a #require checks the entry IS the restored session), then cancel the first-life leaf and wait for its final state (its run closes its session). Result on the remote: fails in 0.189 s / 3.164 s: `directory.session(id:)` is no longer the restored session. Cause: FoundationModelsRouter RoutedSessionActorClosing.swift close() calls `sessionDirectory?.unregister(id)`, and RouterSessionDirectoryRegistration.swift unregister(_:) removes `entries[id]` with no check that the entry holds the session that closes. Fix belongs in the Router: unregister only when the entry is the same session object. The test is NOT in the commit (it cannot be green here); its text is in the report for the Router card.

    Test fix (in cutChain, so each continuing test gets it): (1) the first-life leaf waits on `.waitInFirstLife(firstLifeLeafGate)`, a gate that no test opens; the restored leaf passes that step and waits on `leafGate` as before. (2) the leaf-prompt wait also ends at the first `runSettled` of the root session, or at the end of its events. `NestedRunTests.firstSettlement` was not used: it records an issue when the events end (the orderly-quit tests close the root), which failed two tests in the first run. (3) `waitForChildren` (NestedRunTests.waitUntil on phase == .waitingForChildren, ends with the run) for the first-life caller, and for the middle when no firstMiddleGate holds it. `.timeLimit` removed from aFailedMarkStillGivesTheResult.
    RED of the bound: a temporary caller play with no start of the middle: cutChain failed at once at the #require "the chain ended before the leaf" (1.835 s), no hang. Removed after the run.
  timestamp: 2026-12-08T20:31:29.791848+00:00
- actor: claude-code
  id: 01m9bnsaynywsssp4jt57qnbbj
  text: |-
    ### implement — changed
    - evidence: commit 8804054 on worktree-agent-ad59a0ba9816c3759 (not pushed). Full run on the remote: "Test run with 1548 tests in 174 suites passed after 43.310 seconds with 2 known issues", exit 0, 0 new warnings. Restore suite run with the two reds: 30 tests, 4 issues (2 from firstSettlement at end of events, fixed after; the 2 reds as intended).
    - Fact: in the full run, 422 tests report about 43 s, because all tests start at once and wait for threads. The old 60 s limit was near the length of the whole run.
    - Open: the Router defect (unregister by id removes the entry of a newer session with the same id) needs a Router card; the red test text is in the report.
    - next: /review
  timestamp: 2026-12-08T20:33:40.821810+00:00
- actor: claude-code
  id: 01m9bntfa1fgs72v9ycjvqmh3h
  text: '2026-12-08, the FIX is commit 8804054 on branch worktree-agent-ad59a0ba9816c3759, test only (RestoreEndToEndTests.swift). In cutChain: the cut is a real stop (.waitInFirstLife on a gate no test opens); the wait for the leaf prompt ends at the root''s first runSettled or the end of its events; the restore waits until the first-life caller and middle wait for their children. The time limit of aFailedMarkStillGivesTheResult is removed. Red for the wait bound: failed at once (1.835 s). The full remote run passed 1548 tests. The likely cause of the 60-second failure is LOAD: in a full run 422 tests each report about 43 s, because each test starts at once. A Router defect was found (card 01M9BNT7QS) and sent to the Router. NEXT: cherry-pick 8804054 onto main after the pin lane, review, push.'
  timestamp: 2026-12-08T20:34:18.049795+00:00
position_column: done
position_ordinal: ffd380
title: RestoreEndToEndTests aFailedMarkStillGivesTheResult waits on a time limit
---
Found while working ^m36019c: RestoreEndToEndTests `aFailedMarkStillGivesTheResult` ("a restored child whose end mark fails gives its result, and the journal of its caller has the completed call") still has `.timeLimit(.minutes(1))`. Rule of the user: a test that waits on a time is a bad test. Find what it waits on (`callerRun.result()`, `report.restored[1].result()`) and give each wait an event or an end of a run, as ^m36019c did for `callerAnswersBeforeTheRestoredChildEnds`; then remove the time limit. Prove red (the gate in the wrong order fails at once, never hangs), then green.

Also seen: `cutChain` waits with `NestedRunTests.arrival(ofPromptContaining:)`, which has no end when the chain breaks before the leaf prompt. A bound by the end of the caller run did not work: `runner.runs(caller: root.id)` is empty when `root.respond` returns.

## Acceptance Criteria
- [ ] The test has no time limit and no wait on a clock.
- [ ] Red, then green.

#bug #test