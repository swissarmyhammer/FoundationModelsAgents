---
assignees:
- claude-code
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