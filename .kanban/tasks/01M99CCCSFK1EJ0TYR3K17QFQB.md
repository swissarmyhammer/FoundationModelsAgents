---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m99hhpq7z9vctazp0mck8mrx
  text: '2026-12-07, lane F done on branch lane/aliases: ede35f3 (each @OperationParam alias list names a list of AgentsAliases.swift: idNamesWithNoDisplayName, agentIDAliases, loneScheduleIDNames, promptNames; agentVerbs check←status; otherToolIDNames once; Extras NounAliasTable.adding(verbs:) replaces the own addVerbs). New test "an operation on one item declares the aliases of its id from the table" red then green. 18 failing cases in "Agents aliases" come from the Extras 1768128 ignored-key line (the same without the diff); lane A fixes them. Optional Extras API (not needed): a public paging alias list (limit←first, cursor←after) for ListDiagnostics; read/fetch as aliases of show in catalogVerbs. Not done: the schedule table from Extras makeSecondNoun (it changes endpoint names; S5/S6/S7).'
  timestamp: 2026-12-08T00:41:07.559730+00:00
position_column: done
position_ordinal: ffc280
title: 'Aliases from the table: each alias once (15 repeated @OperationParam alias lists, tool-only verbs)'
---
From the coordinator's audit (2026-12-07): 15 places where an `@OperationParam(aliases:)` repeats a list of this package's own alias table (AgentsToolOperations.swift:65, :195; AgentsToolScheduleOperations.swift:23, :142, :245, :272, :299, :327; AgentsToolWriteOperations.swift:196; AgentsToolEnableOperations.swift:18, :46), and verbs that only the tool has (start ← run, cancel ← stop, check ← status). Each alias comes from the table one time. Lane F (worktree lanes/aliases, branch lane/aliases).

## Acceptance Criteria
- [ ] No alias list is written twice; the names a model sees do not change.
- [ ] If Operations cannot read a table, the needed API lines go to Extras.