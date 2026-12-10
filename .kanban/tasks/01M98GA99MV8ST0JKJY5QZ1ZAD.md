---
assignees:
- claude-code
position_column: done
position_ordinal: ffe980
title: HANDOFF 2026-12-07
---
HANDOFF, FoundationModelsAgents (/Users/wballard/github/swissarmyhammer/FoundationModelsAgents). No build or test ran for this step.

MAIN = 699b69b (origin/main). Tested: 5e61bfb is the last code commit, with 1214 tests passing and a clean review. 699b69b adds only a card comment. `Package.resolved` is not in git; the local build used Extras 526efe9 and the metadata registry f02427f. Run `swift package update`, and also `swift package --package-path IntegrationTests update` for the nested package.

BRANCH wip/restore-pairs = 2bbae60 (pushed), not tested in full: each new test passed alone; the full suite and the review did not run. It has `ScriptedAgentStep.waitInFirstLife(_:)` (holds a session only before its restore) and the gate tests PAIR1-M and PAIR2-A/B in RestoreEndToEndTests. Next step: P3 (the restored middle run answers its resume prompt before and after the leaf result), then names and docs for the tests that stay, a full run, the review, and a merge to main.

NOTHING IS ONLY LOCAL now. The scratchpad has only logs.

ORDER OF OPEN WORK
1. Schedule noun design, before any code: points (1) to (6) of the message of the coordinator. Decided: its own `schedules` tool and endpoint in this package (user); a top-level item in the UI like skills and agents (user); not a direct tool by default. To decide: the owner and the store (session, folder or user; my expected recommendation is a file in a layer, user and project, as for agents), and the folder of a firing with no open session.
2. Restore card 01M974KCEZ96XESQH2STXJB9HE: P3. P1 (caller and middle halves) and P2 (both orders) are cleared. The card also lists the 3 subscription tests that wait on a time; they need a seam.
3. Cards that wait for the move to Extras 4f2922f (its catalog check makes the conformance tests red until they are done):
   - 01M98ACRGQ6FGC7JVKCYEP93R9 core operations: `edit agent` gets `enabled`; `find agents` goes into search (the guide of `query` names `enabled:true`); remove the caller branch of `send agent`; keep `send caller`. Its schedule rows (enable/disable/remove schedule with the aliases pause, resume and cancel) move to the schedule noun.
   - 01M988D6A98RY7VW99D93NSJSM pages of 10 (`ListPaging`/`Page`/`GraphQLPage` of Extras 4f2922f; `diagnostics` on one `Agent` stays a plain field).
   - 01M989X53CH8XX87Z0M4J2VTAG `find` as a search alias (`findAgents` was removed in c7b7950).
   - 01M989X0YAFNX3HC4Q6XKB1HXV endpoint fields for the verbs that run work: design first (fields, run id at once, result by check or subscription).
4. Card 01M98E5PD5XHCKH8V3KSCK4HAR: a record of a result that goes only as mail (design, needs the Router or a second record).

DECISIONS NOT YET IN CODE: pages of 10 with a stable cursor (contract 83eb5bfb); every verb in GraphQL (f06aadeb, rule 5); `find` is search only; enable and disable are standard operations (7ae20851), and `edit <noun>` takes `enabled`; keep `send caller` and remove the `send agent` caller branch; `remove schedule` is canonical with the alias `cancel`; `pause` and `resume` are aliases (they go to `AgentsAliases.schedule`, now the schedule noun); `findAgent` goes away when Extras says so.

WAITING FOR OTHERS
- Extras: its word on `findAgent`.
- Extras: the one reader for parameter spellings. Then write the test of the conflict for `agent`, `agentId` and `agentID` with a different value in check, cancel and send agent.
- The registry owns the search cursor; de0f02a says that it holds the ids. Check that for the pages card.
- The note on `send message` of `sessions` against `send agent` went to Multitool.

PROCESS: one build or test at a time; one review at a time; prove each new test red, then green; push only tested work; commit trailer "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"; no work before "resume".

INPUTS FOR THE SCHEDULE DESIGN (decisions of the user, 2026-12-07)
- A schedule is a top-level noun with its own tool `schedules` and its own endpoint, in this package (FoundationModelsAgents), beside `agents`, with its own names, alias table and conformance test.
- The app shows Schedules as a top-level item with the same treatment as Skills and Agents (list, search, filter, edit, enable, disable, tag). So a schedule must be found with no session, and it must stay after a session closes.
- A schedule has three things: the schedule or cron (when it runs), the agent by name or the default agent, and the prompt text.