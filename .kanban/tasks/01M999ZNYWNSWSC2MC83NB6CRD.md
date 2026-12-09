---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m99a13bm66k399yc5abthxha
  text: '2026-12-07, ACPAgent: on Router da6a96f0 the fork tests pass; its close no longer waits for a prompt (ConnectionCloseTests.aDroppedWireDuringAHeldPromptEndsTheTeardownBeforeThePromptEnds). Its tests that restore or re-drive runs: RedriveInterruptedRunsTests, ResumeNestedSessionsTests, ResumeChildSyncTests, RestoredRunStateTests, TaskPromptRecordRestoreTests, RunToolSelectionTests, SubagentInstructionsTests, ResumeWireTests, ChildSessionUsageTelemetryHooksTests, RestoreChatTemplateTests. Many ended with the harness close that hung, so the 76 drivers may be a result of that hang. ACPAgent runs them under its hang watcher with a count of open drivers at the end and sends the names of the tests that leave a driver. Wait for that list before work here.'
  timestamp: 2026-12-07T22:29:43.412255+00:00
- actor: claude-code
  id: 01m9dr39jnf6ypk8gxnxj8pgp3
  text: |-
    Finding (2026-12-09): the 76 tasks in s3full3.hang.txt are NOT waiting. They are driver tasks that ENDED, kept in memory by their Task handle (AgentRun.storage.driver).

    Proof (standalone, /tmp/sah-shared/repro/done.swift, signed with ent.plist for swift-inspect): a detached task runs a `[weak a]` closure that awaits an actor two times, and `await t.value` returns. Then `swift-inspect dump-concurrency` shows that ENDED task as `flags=future`, top frame "partial apply for closure #1 in make(_:)", resume function "closure #1 in make(_:)". This is the same form as the dump. A task that really waits to go onto an actor shows `flags=future|enqueued` and is in the job queue of that actor (hop.swift). The dump's tasks have no `enqueued` flag and are in no queue. The two "zombie" actors have garbage flags (distributedRemote) and so are freed memory.

    Thus the defect is retention: 76 AgentRun objects (and thus their runners) stay alive after their tests end. An ended task holds only its result; the AgentRun that holds the handle is the leak.

    Agents check: a restored, re-driven run with a host caller (RestoredRunFixture), whose test lets go of the runner with no stop(), releases the run and the runner (weak references are nil after the end; run once at 53e448b). I did not keep that test: the release races the teardown of the ended task, so the test could be flaky. In this path Agents keeps no cycle.

    For ACPAgent: find what keeps the runner or the AgentRun after a test ends (for example the session table of the host, the AgentRunHost closures, or a test-wide static). `leaks` or a memgraph of the test process at the end shows the owner.

    Not fixed here (a separate point): if a host claimCompletion or callerMail never returns, AgentRun.conclude waits, and runner.stop() also waits (stop awaits finalState, which is driver.value). Agents does not cancel the driver task at stop.
  timestamp: 2026-12-09T15:52:33.109830+00:00
position_column: done
position_ordinal: ffe480
title: Drivers of re-driven restored runs stay in the resultMail closure of restoreChild (76 in ACPAgent's dump)
---
From the fork-hang work (01M992JM1N), 2026-12-07. ACPAgent's dump s3full3.hang.txt (/private/tmp/claude-501/-Users-wballard-github-swissarmyhammer-FoundationModelsACPAgent/a4ce37e4-990f-4ffa-a278-97527ed786e6/scratchpad/) holds 76 driver tasks of re-driven restored runs, from OTHER tests, each waiting in AgentRun.conclude on the resultMail closure of AgentRunner.restoreChild (top frame and resume function: the closure itself; it awaits only self.completeClaim and self.mailCaller). They are not the fork hang; they are a leak: the tests end, and these tasks never end.

Questions: what does the closure wait for when the test's runner is gone or its actor is released (the dump's ACTORS list shows actors "zombie-ready-for-deallocation" with jobs queued; the closure holds a strong self after `guard let self`)? Does a stop of the runner end them? A run must never keep a task that waits for ever after its runner or its test ends.

Work: reproduce in Agents with a gate test (an event end, never a slot-blocking hang): a restored, re-driven run whose test ends without stop(); then check whether its driver ends. Asked ACPAgent which of its tests re-drive restored runs and end without stopping the runner.

## Acceptance Criteria
- [ ] The cause of the stuck drivers is known, with a gate test.
- [ ] No driver task stays after its runner stops or is released.

#bug