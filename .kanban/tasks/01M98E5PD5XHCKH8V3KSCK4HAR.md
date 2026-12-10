---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9f0g90tcqnr18g9nwx5dwkm
  text: '2026-12-09: recommendation sent to the coordinator. A Router API, `RouterSessionDirectory.recordCompletedCall(_:of:outcome:detail:)`, writes the completed call into the journal of a caller that is not live (the record that `runStatuses(of:)` reads). Agents calls it in place of the failed claim, before the mail. Rejected: reading the caller''s messages.jsonl for the child''s mail, because `send caller` mail and the result mail are told apart only by their text. Waiting for the coordinator, then the request to the Router.'
  timestamp: 2026-12-10T03:38:41.562614+00:00
- actor: claude-code
  id: 01m9f0gypjpbspe8ykn5x3gn9q
  text: '2026-12-09: the coordinator agreed to the Router API, with two conditions: (1) when the record write fails (full disk), the work must not run two times in silence; (2) the record is the same one that a claimed call writes (one reader, runStatuses(of:)). Request sent to the Router, with the recommendation (a): the call throws, and Agents sends a person notice through the host''s personNoticeSink. The alternative (b) is a run-key field on the mail, which also needs Extras. Agents adds a test with a record write that fails. Waiting for the Router.'
  timestamp: 2026-12-10T03:39:03.762741+00:00
- actor: claude-code
  id: 01m9f0hztgfr699dfwr5t21es3
  text: '2026-12-09: the Router chose (a), card ^r59m5sz: `RouterSessionDirectory.recordCompletedCall(_ key: RunKey, of caller: ULID, outcome: OperationOutcome, detail: String?) async throws`, the same completion record as a claimed call. A failing write throws (Agents sends the person notice); a live caller throws `liveSession` (use completeClaimedRun); `heldByAnotherDirectory` under the one-root rule; an unknown caller or a key that was never opened gives a typed error. Waiting for the Router main id. Plan: in AgentRunner.completeClaim, a caller that is not a live run and whose host claim fails calls recordCompletedCall through an environment seam; on a throw, a person notice; tests for the record (a second restore skips the child) and for the failing write (a notice).'
  timestamp: 2026-12-10T03:39:37.680380+00:00
- actor: claude-code
  id: 01m9fsze6yhes5jzm8rv3446w3
  text: '2026-12-10: READY. Router main b39f5db4 has `recordCompletedCall(_:of:outcome:detail:) async throws`, the same record as a claimed call. It throws: liveSession (the caller is live, suspended, restoring or closing; use completeClaimedRun), unknownSession, trashedSession, heldByAnotherDirectory, CompletedCallRecordError.unopenedRun, alreadyEnded (a different outcome); the same outcome a second time writes nothing; and the write''s own error (a full disk) is the person-notice case. Next after 01M9AW7HC9 (b).'
  timestamp: 2026-12-10T11:03:52.798141+00:00
position_column: done
position_ordinal: ffec80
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