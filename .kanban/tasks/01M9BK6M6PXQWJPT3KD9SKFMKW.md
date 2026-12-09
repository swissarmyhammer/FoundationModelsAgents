---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bmj1e0nvx8taw96bme41xc
  text: '2026-12-08, Extras ACCEPTED the two-part error (Extras main 177138f, docs/SHARED-SURFACES.md "The two-part error", Extras card ^km5bttc). For each error there are TWO texts. `CodedError.message` is for a PERSON: Apple style, contractions, no operation, tool, field or argument names (for example: "coder" is read-only, so it can''t be moved to the Trash.). The new `CodedError.correction: String?` (default nil) is for the MODEL and names the group field or tool op to use next. GraphQL gives `extensions.correction`; the tool answer is ONE shared render {"code","message","correction"} from the same value. So state each error ONE time as a CodedError (AgentWriterError, ScheduleWriterError, AgentsGraphError and the tool refusals). Work on a BRANCH; merge when the Extras part is on main (after Extras'' GraphQL field identity and Needs Input work). It is additive and is NOT a condition of step 5 or the exposure release, so the depends_on on the exposure card is removed. The person texts are user-facing: send them to the coordinator before the merge.'
  timestamp: 2026-12-08T20:12:13.120108+00:00
- actor: claude-code
  id: 01m9btx86gew9m0dax9y8sh05c
  text: '2026-12-08, Extras main 9043a0e has CodedError.correction in code. message = the person text (Apple style, no operation or field names); correction = the model text (for example Trash.searchCorrective(group:)). The tool path renders error.toolAnswer {"code","message","correction"}; GraphQL gives message plus extensions.correction; OperationError is a CodedError too. START: on a branch, from main AFTER the OperationDescribing lane (01M9BN499B) lands, because that lane moves the Extras pin to the newest main (>= 9043a0e). Every person text goes to the coordinator for the user before the merge.'
  timestamp: 2026-12-08T22:03:11.952178+00:00
- actor: claude-code
  id: 01m9bvzrtzndq2e6mmf0wbv5ra
  text: '2026-12-08: STUCK at the first start; no change. Extras 3c82ed2 (our pin) does NOT hold CodedError.correction or toolAnswer. They come in Extras 9043a0e, which is an ancestor of Extras main 9fb2633 and not of 3c82ed2. The pin lane on main (01M9BNT7QS) now also moves Extras to 9fb2633 or newer. Note: 9043a0e makes a resolver''s OperationError give its own code and the person text, not INTERNAL. Restart this card on a branch from main AFTER that pin move lands. The idle worktree is removed; the empty branch two-part-errors was never pushed.'
  timestamp: 2026-12-08T22:22:03.103667+00:00
- actor: claude-code
  id: 01m9c1e5g6pq4t29ntv3zx3b31
  text: '2026-12-08 restart on branch two-part-errors from origin/main 49df933. Extras pin 9fb2633 has CodedError.correction and toolAnswer (checked). Research: AgentWriterError and ScheduleWriterError are not CodedError today; the endpoints map them to AgentsGraphWriteError / SchedulesGraphError with a second set of GraphQL texts. Plan: each writer error becomes a CodedError with the endpoint code of today, a person message and a model correction; the endpoints throw it directly (codes do not change); the tools answer error.toolAnswer. AgentWorkRefusal, SessionAgentRefusal, AgentsToolRefusal, ScheduleInputRefusal and the start refusals of a schedule become CodedErrors too. The one-text renders "CODE: message" (AgentsToolText.refusal(of:), pageRefusal, AgentsToolWriteText.refusal, SchedulesToolText.refusal) go. The tool guides of parameters that exist stay; the SDL descriptions that name tool ops name the group field. RED: new TwoPartErrorTests (three keys of a tool answer, extensions.correction, a person text names no op or field) fail as expected.'
  timestamp: 2026-12-08T23:57:17.702582+00:00
- actor: claude-code
  id: 01m9c44tv2gveeaj5ffr1w8bvb
  text: |-
    ### implement — changed
    - evidence: branch two-part-errors, commit ccf8b48 (pushed; main not touched). Full remote run `swift test`: 1570 tests in 177 suites passed, 2 known issues (unchanged), no new warnings. Goldens agents.graphql and schedules.graphql recorded locally (SDL descriptions only).
    - Person texts for the coordinator: /tmp/sah-shared/agents-person-texts.md (each message with its code).
    - Converted: AgentWriterError (+readOnlyTrash, invalidLayer), ScheduleWriterError, AgentsGraphError, AgentsGraphWriteError (now layerReadOnly, invalidLayer, notLoaded), SchedulesGraphError (catalogNotLoaded, notLoaded), AgentWorkRefusal, SessionAgentRefusal (reason removed: message + correction), AgentsToolRefusal, ScheduleInputRefusal, new ScheduleStartRefusal. The endpoints throw the writer errors directly; codes unchanged. Tools answer toolAnswer. Corrections name the group field (lowercase clause "use X in the group `g`, through the `graphql` tool").
    - Kept on purpose (rule: a tool op may stay while the tool has it): the tool SUCCESS answers on the card list (SchedulesToolText noSchedules/readingCut/restoreSentence/trashNext/search cut; AgentsToolText search cut/readingCutAgent/restoreSentence; AgentsToolWriteText.trashNext) and the tool parameter guides. Not converted: the plain code-less correctives noCaller, callerNotReachable, pendingCallOfAnotherTool, unknownRun, didNotLoad (no error type, not on the card).
    - Discovery: the person-facing `machine` field of an unassigned schedule held the model hint "call edit schedule"; now "No Mac is set to run this schedule." and the hint is only in the tool line.
    - next: /review
  timestamp: 2026-12-09T00:44:37.602992+00:00
- actor: claude-code
  id: 01m9c45rksrccsj43ygph28msx
  text: '2026-12-08: DONE on branch two-part-errors ccf8b48 (pushed), based on 49df933 with Extras 9fb2633. The full run passed 1570 tests. 12 error types (AgentWriterError, ScheduleWriterError, AgentsGraphError, AgentsGraphWriteError, SchedulesGraphError, AgentWorkRefusal, SessionAgentRefusal, AgentsToolRefusal, ScheduleInputRefusal, the new ScheduleStartRefusal, blankQuery, agentNotFound) use one CodedError with a person message and a model correction. Both tools answer error.toolAnswer. The codes are unchanged (a refusal with no code before uses UNKNOWN_OPERATION or INVALID_AGENT). SessionAgentRefusal.reason is removed. New TwoPartErrorTests (7 tests, 85 samples). The person texts are in /tmp/sah-shared/agents-person-texts.md, sent to the coordinator for the user. OPEN: (a) success answers still name tool ops; (b) five plain refusals with no code (noCaller, callerNotReachable, pendingCallOfAnotherTool, unknownRun, didNotLoad); recommended: convert them too. WAITS for the coordinator''s release and the user''s word on the texts. A rebase onto main follows (the field-marks lane moves Extras).'
  timestamp: 2026-12-09T00:45:08.089237+00:00
- actor: claude-code
  id: 01m9c5hfmhmyeztc4qfq15t89s
  text: '2026-12-08: converting the five plain refusals on branch two-part-errors (base ccf8b48, Extras pin kept at 9fb2633; main''s Package.resolved had moved to Extras 4aec169, set back locally). Codes, no new code: noCaller and callerNotReachable -> AgentWorkRefusal.invalid (INVALID_AGENT); unknownRun and pendingCallOfAnotherTool -> AgentWorkRefusal.notFound (NOT_FOUND, the same code that the endpoint gives for an unknown run); the schedules tool''s file that did not load -> new case ScheduleInputRefusal.notLoaded(id:reason:file:) (INVALID_SCHEDULE, the code of SchedulesGraphError.notLoaded). The list line of a file that did not load is a success answer and stays. RED seen: 5 new code checks failed (3 in TwoPartErrorTests, 1 each in CheckPendingCallTests and CallerMailRouteTests).'
  timestamp: 2026-12-09T01:09:00.689404+00:00
- actor: claude-code
  id: 01m9c73sy9b8nvn69160qss0by
  text: |-
    ### implement — changed
    - evidence: branch two-part-errors, commit da72cc7 (pushed; main not touched). Full remote run `swift test`: 1573 tests in 177 suites passed, 2 known issues (unchanged), no new warnings in package code.
    - The five plain refusals are CodedErrors and the tools answer toolAnswer. No new code: noCaller INVALID_AGENT "This message has no one to go to."; callerNotReachable INVALID_AGENT "The message couldn’t be delivered."; pendingCallOfAnotherTool NOT_FOUND "That ID isn’t a run. It belongs to a request that’s still in progress."; unknownRun NOT_FOUND "There’s no run with the ID “<id>”."; ScheduleInputRefusal.notLoaded INVALID_SCHEDULE "The schedule “<id>” couldn’t be loaded."
    - Discovery: the person-text check refused the first noCaller text ("There’s no one to send this message to.") because "send" is an op or field name.
    - Samples added to TwoPartErrorSamples (6 cases), person texts appended to /tmp/sah-shared/agents-person-texts.md. Tests: 3 new code checks in TwoPartErrorTests; the plain-text comparisons in SendCallerTests, CallerMailRouteTests, CheckPendingCallTests, SendAgentTests, AgentSchedulingTests, CheckAfterStartTests, AgentsToolOperationsTests, AgentsAliasesTests, AgentsToolShowTests now compare the toolAnswer.
    - next: coordinator review of the five new person texts
  timestamp: 2026-12-09T01:36:29.641045+00:00
depends_on: []
position_column: doing
position_ordinal: '8780'
title: 'Errors and answers: a person''s text names no operation; the model''s correction names the group field'
---
Coordinator rule 2026-12-08 (after the release of step3-exposure, on main): an error has a CODE and TWO texts for two readers. (1) The text that a PERSON reads in the app is in Apple's style and names NO operation, tool or field ("This agent is turned off."). (2) The guidance for a MODEL, the correction part of the answer, names the GROUP field (update, restore, show, list, add).
TODAY EACH ERROR HAS ONE TEXT: AgentWriterError.message (Registry/AgentWriterError.swift:134) and ScheduleWriterError's message say "what is wrong, and how to correct the call", and both the tool and the endpoint error use it (AgentsGraphError.message:40 is the same one-text form). So WAIT for Extras to give the two-part form, one time for each package. Do not build our own.
TEXTS THAT NAME A TOOL OPERATION (git grep at 018d30b):
- Registry/AgentWriterError.swift: 120 (list agents, Trash), 145 (edit agent), 150 (add agent with layer), 166 and 169 (edit agent with content), 189 (edit agent), 243 (list agents / add agent), 248 (add agent with layer)
- Schedule/ScheduleWriterError.swift: 98 (edit schedule), 118 (edit schedule), 128 (list schedules, Trash), 188 and 192 (list schedules / add schedule)
- Schedule/ScheduleDefinitionRules.swift:317 and Schedule/ScheduleState.swift:151 (call edit schedule … machine: "this"; the model-only move hint)
- ScheduleTool/SchedulesToolText.swift: 16 (add schedule), 26 (show schedule), 30 and 34 (restore schedule / empty trash), 99 (search schedules)
- Tool/AgentsToolText.swift: 103 (search agents), 137 (show agent), 170 (restore agent), 531 (enable agent; changed on the exposure branch)
- Tool/AgentsToolWriteText.swift:77 (restore agent / empty trash)
- Tool/AgentsToolGuides.swift:22-23 and Tool/AgentsToolWriteOperations.swift:30,115 (guides; model text)
- ScheduleGraph/SchedulesGraphSchema+Mutations.swift:65,143-144 (SDL descriptions name tool operations: model text, names the group field instead)
- Extras' Trash.searchCorrective (Extras has it)
#surface