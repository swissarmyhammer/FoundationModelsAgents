---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m98bhhecmh75wenh14vjq507
  text: |-
    2026-12-07, one full run at a load average near 97 (log /private/tmp/claude-501/s/678629706065/scratchpad/test-uk.log), four tests passed the time limit of 60 seconds:
    - RestoreEndToEndTests "a caller that answers the result of a restored child before the child ends still finishes" (RestoreEndToEndTests.swift:302).
    - AgentsGraphScheduleTests "a firing and its result give a change each, and the schedule has the last result" (:163), with ChangeEvent.swift:85 responses.next() empty.
    - AgentsGraphScheduleTests "the release of a runner with no stop removes its schedules" (:225), the same ChangeEvent line.
    - AgentsGraphTests.theEndpointConforms: "The subscription alias probe ... agentChanges(after:) ... gave no response within 10.0 seconds."
    The run before (load ~80) and the run after (load ~53) passed with the same tests. Not run again to see it. The read of the restore path must include the first test. The three subscription tests can wait for a change that came before the subscription started; read that order too.
  timestamp: 2026-12-07T13:36:56.268424+00:00
- actor: claude-code
  id: 01m98cae8d6xjahp7ws8frkxer
  text: |-
    2026-12-07, the read of the restore path of taskPromptRestoresNestedRun, with gate tests (patch: /private/tmp/claude-501/s/678629706065/scratchpad/restore-pairs.patch).

    Pairs whose order nothing fixes:
    - P1, first life: the cut (the leaf at its gate) against the end of the first answers of the caller and of the middle. cutChain waits only for the leaf.
      - Caller half: held by a gate on 2026-12-06; the test passed.
      - Middle half: NOT TESTED yet. A gate step in the middle play also holds the restored middle, because a restored session continues the same play. That deadlocked the test. It needs a wait step that holds only the first life of a session.
    - P2, second life: the answer of the restored caller to its resume prompt against the arrival of the result of the middle. Both orders forced with gates: both pass. Not the cause.
    - P3: the same as P2, between the middle and the leaf. Not tested.

    Related fact (^qdjsh5): a restored caller with no open child and no mail finishes at once with its own resume text. So a result that does not reach the caller is lost, with no hang.

    Next: a one-life wait step in ScriptedAgentModel, then the middle half of P1, then P3.
  timestamp: 2026-12-07T13:50:32.205345+00:00
- actor: claude-code
  id: 01m98e5rxjq2a4vnmbrb6ajmvy
  text: 'The coordinator (2026-12-07): the three subscription tests that passed the time limit at a load of 97 wait on a time, and that is the fault. They need a seam that tells the test when the subscription is open and when the change is in the log, so that no wait depends on a time: AgentsGraphScheduleTests (:163, :225, with ChangeEvent.swift:85 responses.next()) and the conformance probe of `agentChanges` (10 seconds, in the conformance check of Extras). The restore test at RestoreEndToEndTests.swift:302 stays on the list of the pairs.'
  timestamp: 2026-12-07T14:22:56.434117+00:00
- actor: claude-code
  id: 01m98ehv2nxsd8xnvx5b9ch4qx
  text: |-
    2026-12-07 08:30, stopped for the pause of the user (09:00 to 10:00).

    Done, not committed (the working tree has it):
    - `ScriptedAgentStep.waitInFirstLife(_:)` in Tests/.../Support/ScriptedAgentModel.swift, with `ScriptedTranscriptText.hasPrompt(_:in:)`: it holds a session only while its transcript has no restored-run prompt.
    - RestoreEndToEndTests: `cutChain` has `restoredCallerGate` and `firstMiddleGate`; the tests `pairTwoResultFirst`, `pairTwoResumeFirst` (P2, both orders) and `pairOneMiddle` (P1 middle half, with and without the hidden leaf prompt). All pass alone.

    Results: P1 caller half, P1 middle half and P2 (both orders) give the text of the middle. None is the cause.

    Next after the pause: P3 (the restored middle answers its resume prompt before and after the leaf result), then a full run, the review, and a commit of the gate tests with proper names, or their removal.
  timestamp: 2026-12-07T14:29:31.861721+00:00
- actor: claude-code
  id: 01m98nafpaqn472qtx45snmh0t
  text: '2026-12-07 10:40, P3 done (working tree on wip/restore-pairs, not committed yet). `cutChain` has `restoredMiddleGate`. New tests PAIR3-A (the restored middle answers its resume prompt after the leaf result; the check that the middle is at the gate comes after the leaf result) and PAIR3-B (it answers before; the check reads its last reply while the leaf is held). Red seen with the gate removed and the leaf opened first: both fail at once (0.3 s). Green: PAIR1-M x2, PAIR2-A/B, PAIR3-A/B pass. Result: no pair that the card named is the cause. Pins of this run: Extras 526efe9, Router 32f508b (443f9d5 needs a newer Extras), registry f02427f. Next: full run, review, commit, merge; the coordinator decides the close.'
  timestamp: 2026-12-07T16:27:50.858511+00:00
- actor: claude-code
  id: 01m98nsrp2hjjtje0yrn5dfyw4
  text: 2026-12-07, closed by the decision of the coordinator. Cause not found; each order that the card named is tested with gates (PAIR1 caller and middle halves, PAIR2-A/B, PAIR3-A/B); the one failure of 2026-12-06 came under a load of about 100. Full run 1219 tests pass; review clean (one finding fixed in b6f8a5a). Commits 2bbae60, 91e703f, b6f8a5a, merged to main. The tests that wait on a time are card 01M98NB1C71SKQYQT48M36019C.
  timestamp: 2026-12-07T16:36:11.586970+00:00
position_column: done
position_ordinal: ffb380
title: RestoreEndToEndTests.taskPromptRestoresNestedRun failed one time in a full run
---
## What

On 2026-12-06 a full `swift test` failed one time in `RestoreEndToEndTests.taskPromptRestoresNestedRun` ("a nested run that a kill cut before its first generate is restored with its task prompt"). The result of the restored caller did not contain `e2e-middle`. The cause is not known.

## Facts

- The change in the working tree was only guide texts of the `agents` tool, on top of 18e2731.
- The suite alone passed 6 times. The full run passed 8 times after the failure.
- Idea that an experiment did not confirm: the cut comes before the caller records its first answer. A gate held that answer until the middle run ended, and the test passed. The same cut of the middle run is not tested.
- `cutChain` waits only until the leaf is at its gate. It does not wait for the end of the first answers of the caller and the middle.
- The test now gives the result text in the failure message.

## Acceptance Criteria

- [ ] The cause is known, and a gate test shows it.
- [ ] The fault is corrected in the source or in the test, where the cause is.

#bug