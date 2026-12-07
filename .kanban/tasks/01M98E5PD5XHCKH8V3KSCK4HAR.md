---
assignees:
- claude-code
position_column: todo
position_ordinal: '8580'
title: A result that goes only as mail needs a record that the restore can read
---
## What

When the end mark of a restored child fails (for example on a full disk), the run still gives its result (^qdjsh5). When its caller claimed the call, the journal of the caller has the completed call, and the next restore marks the child ended and does not run it again. When the caller could not claim the call, the result goes only as mail (`AgentRunner.mailCaller`), and nothing that the restore reads records it. The next start then restores the child again, and its work runs two times. The docs (`RunningAnAgent.md`, `README.md`) say that this case exists.

## Design to agree with the coordinator

- The mail of a result carries the start call key of the child, and the Router records it in the journal of the caller, so that `RouterSessionDirectory.runStatuses(of:)` gives the call as completed. This is a change in FoundationModelsRouter, or a second record that this package writes.
- The restore then treats such a call as it treats a claimed call today.

## Acceptance Criteria

- [ ] A test: a restored child that cannot be claimed, with a failed mark, gives its result as mail, and a second restore does not run it again.
- [ ] The docs no longer name the case.

#bug