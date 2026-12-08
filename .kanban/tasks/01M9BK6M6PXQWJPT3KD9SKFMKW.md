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
depends_on: []
position_column: todo
position_ordinal: a480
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