---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m99a13bm66k399yc5abthxha
  text: '2026-12-07, ACPAgent: on Router da6a96f0 the fork tests pass; its close no longer waits for a prompt (ConnectionCloseTests.aDroppedWireDuringAHeldPromptEndsTheTeardownBeforeThePromptEnds). Its tests that restore or re-drive runs: RedriveInterruptedRunsTests, ResumeNestedSessionsTests, ResumeChildSyncTests, RestoredRunStateTests, TaskPromptRecordRestoreTests, RunToolSelectionTests, SubagentInstructionsTests, ResumeWireTests, ChildSessionUsageTelemetryHooksTests, RestoreChatTemplateTests. Many ended with the harness close that hung, so the 76 drivers may be a result of that hang. ACPAgent runs them under its hang watcher with a count of open drivers at the end and sends the names of the tests that leave a driver. Wait for that list before work here.'
  timestamp: 2026-12-07T22:29:43.412255+00:00
position_column: todo
position_ordinal: '9480'
title: Drivers of re-driven restored runs stay in the resultMail closure of restoreChild (76 in ACPAgent's dump)
---
From the fork-hang work (01M992JM1N), 2026-12-07. ACPAgent's dump s3full3.hang.txt (/private/tmp/claude-501/-Users-wballard-github-swissarmyhammer-FoundationModelsACPAgent/a4ce37e4-990f-4ffa-a278-97527ed786e6/scratchpad/) holds 76 driver tasks of re-driven restored runs, from OTHER tests, each waiting in AgentRun.conclude on the resultMail closure of AgentRunner.restoreChild (top frame and resume function: the closure itself; it awaits only self.completeClaim and self.mailCaller). They are not the fork hang; they are a leak: the tests end, and these tasks never end.

Questions: what does the closure wait for when the test's runner is gone or its actor is released (the dump's ACTORS list shows actors "zombie-ready-for-deallocation" with jobs queued; the closure holds a strong self after `guard let self`)? Does a stop of the runner end them? A run must never keep a task that waits for ever after its runner or its test ends.

Work: reproduce in Agents with a gate test (an event end, never a slot-blocking hang): a restored, re-driven run whose test ends without stop(); then check whether its driver ends. Asked ACPAgent which of its tests re-drive restored runs and end without stopping the runner.

## Acceptance Criteria
- [ ] The cause of the stuck drivers is known, with a gate test.
- [ ] No driver task stays after its runner stops or is released.

#bug