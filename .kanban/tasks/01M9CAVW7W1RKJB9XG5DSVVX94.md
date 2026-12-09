---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9creqc6bd4mhg9s4rt2bvx5
  text: 'Research (implement). Since 5e61bfb (2026-12-07, after the ACPAgent read at b60bdf10) AgentRun.conclude already calls resultMail when the mark fails (mark != .suspended), so the claim of the caller completes on a failed mark today; aFailedMarkStillGivesTheResult and RunEndedMarkTests.failedMarkStillMails pass on main. What is missing for the decision: the claim carries no reason. Plan: SessionEndMark.failed carries the error text; conclude adds the two-part error AgentRunEndError.notSaved(reason:) (code INTERNAL) as its toolAnswer after the result text in the detail of the claim (and in the mail when there is no claim). The claim outcome stays the outcome of the run (succeeded for a finished run): a later restore finds the unended run, sees the completed call, and marks it ended with the reason of the run (endSessionOfCompletedCall maps the outcome to the end reason, so a .failed outcome would mark a finished run as failed). No end mark is written by conclude. RED is on the reason: the old code gives the end without it, and the test fails at once when the caller''s result arrives.'
  timestamp: 2026-12-09T06:39:33.254059+00:00
- actor: claude-code
  id: 01m9csycg8d59byc7nektyqg2y
  text: |-
    ### implement — changed
    - evidence: commit baf05fa on worktree-agent-a4d54dbda44be1311. 9 files: Sources/FoundationModelsAgents/Run/AgentRunEndError.swift (new), Run/AgentRun.swift (conclude → callerReport), Run/AgentEnvironment+SessionEnd.swift (SessionEndMark.failed(reason:)), README.md, docc/RunningAnAgent.md, Tests RunEndedMarkTests, RestoreEndToEndTests (shared helper restoreWithFailedMiddleMark + 2 new tests), Support/RestoredRunFixture (claimDetails record), Support/TwoPartErrorSamples (AgentRunEndError.notSaved).
    - caller gets: claim completed with the run's own outcome; detail = report(of: final) + "\n\n" + AgentRunEndError.notSaved(reason: String(describing: error)).toolAnswer (same text as mail when no claim). No end mark written.
    - RED: failedMarkCompletesClaimWithReason failed at 0.375 s, aFailedMarkGivesTheReasonToTheCaller failed at 0.726 s (expectation after the caller's result; no hang). aFailedMarkLeavesTheRunForALaterRestore passed on the old code (it pins existing behavior).
    - GREEN: 14 tests in 3 suites passed. Full run: "Test run with 1592 tests in 180 suites passed after 31.331 seconds with 2 known issues." No new warnings.
    - Person text added to /tmp/sah-shared/agents-person-texts.md.
    - next: /review
  timestamp: 2026-12-09T07:05:34.984862+00:00
depends_on:
- 01M9C2DKDS1S9JC0GFBBTXMAJK
- 01M9BK6M6PXQWJPT3KD9SKFMKW
position_column: done
position_ordinal: ffdc80
title: A failed end mark still completes the caller's claim (the run stays unended on disk)
---
Coordinator decision 2026-12-08, from ACPAgent's fqdjsh5. Today AgentRun.conclude completes the caller's claim only AFTER markEnded. When the end mark of a restored child fails, a resumed root stays `running` with no end. CHANGE: the live caller's claim completes ALSO when the mark fails, with the mark error as its reason (a two-part coded error: a person message and a model correction); the run stays UNENDED on disk, so that a restore finds it. TEST with an injected mark error (gates, no time): the caller gets the end with the reason; the disk state is unended; a later restore finds the run. Order: after the field-marks lane (01M9C2DKDS) and the two-part-errors merge (01M9BK6M6P). Send the id to foundationmodelsacpagent-76. Related: RestoreEndToEndTests aFailedMarkStillGivesTheResult. #restore #bug