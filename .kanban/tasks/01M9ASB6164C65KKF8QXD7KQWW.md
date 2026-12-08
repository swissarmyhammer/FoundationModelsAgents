---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9av7cj7g5sat35dzev5k4r9
  text: '2026-12-08, Extras checked our goldens against the unified namespace. Step-3 rows: (1) agents `emptyTrash(input: EmptyTrashAgentsInput!)`; (2) schedules `emptyTrash(input: EmptyTrashSchedulesInput!)`. The required `!` part comes first in 01M9AP71EV, by the coordinator''s order; the type rename waits for step 3. (3) `searchAgents` and `searchSchedules` get `filter`. These stay as they are: enable as `update<Noun>(input:{enabled})`, and `startSchedule` as a non-standard field of the group. The work verbs are fields of the agents group; send caller is tool only.'
  timestamp: 2026-12-08T12:49:29.671458+00:00
- actor: claude-code
  id: 01m9ayq2sp93wa2sck3550e6e0
  text: '2026-12-08, Extras main 1f5ad41: the verb families start=run=use and read=fetch=open are now ONE shared table in Extras. At step 3, drop `"start": ["run"]` from `AgentsAliases.showAndStartVerbs` (and `runAgent` -> startAgent in the new `AgentsAliases.run` of the work-verbs commit 1f1a707, if it repeats the family), because the group check names a package that repeats a family.'
  timestamp: 2026-12-08T13:50:29.686612+00:00
- actor: claude-code
  id: 01m9ayvth3j5hpygnynggkw343
  text: '2026-12-08, coordinator: the otherMachine and unassigned move hints (today "call edit schedule … machine: "this"" in the tool line) become endpoint form at step 3 (`update(input: { id, machine: "this" })` in the schedules group). They go where the generated group guidance reads them. Ask Extras where `toolGuidance` takes it from. No hint goes into a field that a UI shows.'
  timestamp: 2026-12-08T13:53:05.059234+00:00
- actor: claude-code
  id: 01m9ayw9qtdez7xa0egkqxtmvr
  text: '2026-12-08, Extras answer: put the move hint in the SDL DESCRIPTION of `UpdateScheduleInput.machine`, for example "To move a schedule of another Mac to this Mac, give `this`." A model reads descriptions through introspection, and a UI does not show them. The generated toolGuidance is only from the table, and GraphQLCatalogGroup has no per-group guidance string. The GraphQLTestKit description check makes each field describe itself. This can be done before step 3 too: it is a description change only.'
  timestamp: 2026-12-08T13:53:20.634110+00:00
- actor: claude-code
  id: 01m9az89rmj96gyt9pyfzvdm8v
  text: '2026-12-08, the coordinator RELEASED one part of step 3, after the S7 push and the pin move: "give the groups" `agents` and `schedules` as an ADDITIVE change, WITHOUT the EmptyTrash rename. Extras origin/main b801a92 has GraphQLCatalogGroup, GraphQLCatalogGroupProviding, with(endpoint:), the standard `cursor`, NamePosition.groupField and the verb families, so drop our own "start": ["run"]. The pilot to follow is Marketplaces 8c23274. Our own fields (startSchedule, the work verbs) keep their names. The feeds are `agentsChanged` and `schedulesChanged`. The endpoint, the tools and the goldens stay. Send Extras and the coordinator each thing that does not fit. The pin move must take Extras >= b801a92. The other step 3 tasks stay HELD.'
  timestamp: 2026-12-08T13:59:53.876218+00:00
position_column: todo
position_ordinal: 9d80
title: 'Step 3: the `agents` and `schedules` groups (GraphQLCatalogGroup) with the standard names'
---
Tool plan step 3 (HELD; needs Extras step-1 GraphQLCatalogGroup id). Give `agents` and `schedules` as groups: static SDL, scope sessionFolder, standard name map (list, show, search, diagnostics, add, update, enable, disable, trash, restore, emptyTrash) from the noun tables; the work verbs and the schedule's own fields beside them. Rename `EmptyTrashInput` to `EmptyTrashAgentsInput` / `EmptyTrashSchedulesInput`. New goldens only at the coordinator's go. Parent: 01M9AS4XQC. #surface