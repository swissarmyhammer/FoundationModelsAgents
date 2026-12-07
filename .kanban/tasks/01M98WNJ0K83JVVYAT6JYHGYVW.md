---
assignees:
- claude-code
position_column: todo
position_ordinal: 8f80
title: RestoreEndToEndTests aFailedMarkStillGivesTheResult waits on a time limit
---
Found while working ^m36019c: RestoreEndToEndTests `aFailedMarkStillGivesTheResult` ("a restored child whose end mark fails gives its result, and the journal of its caller has the completed call") still has `.timeLimit(.minutes(1))`. Rule of the user: a test that waits on a time is a bad test. Find what it waits on (`callerRun.result()`, `report.restored[1].result()`) and give each wait an event or an end of a run, as ^m36019c did for `callerAnswersBeforeTheRestoredChildEnds`; then remove the time limit. Prove red (the gate in the wrong order fails at once, never hangs), then green.

Also seen: `cutChain` waits with `NestedRunTests.arrival(ofPromptContaining:)`, which has no end when the chain breaks before the leaf prompt. A bound by the end of the caller run did not work: `runner.runs(caller: root.id)` is empty when `root.respond` returns.

## Acceptance Criteria
- [ ] The test has no time limit and no wait on a clock.
- [ ] Red, then green.

#bug #test