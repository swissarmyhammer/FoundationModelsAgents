---
assignees:
- claude-code
depends_on:
- 01M9ANP13XNHQCZSYGQ0EHS2F1
position_column: done
position_ordinal: ffcb80
title: emptyTrash takes a required input (agents and schedules endpoints)
---
Coordinator 2026-12-08, by the convention (Extras main c178ffa): `emptyTrash(input: EmptyTrashInput!)`, each field optional. Change Graph/AgentsGraphTrash.swift and ScheduleGraph/SchedulesGraphSchema+Mutations.swift + SchedulesGraphMutations.swift (AgentsGraphOptionalInputArguments -> required input arguments), both goldens, the docc line, the tests that call emptyTrash with no input. Red first: a golden test that expects `input: EmptyTrashInput!`. Push with S7 and the removal. #trash