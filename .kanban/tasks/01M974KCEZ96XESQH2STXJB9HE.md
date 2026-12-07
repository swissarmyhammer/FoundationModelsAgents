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
position_column: todo
position_ordinal: '80'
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