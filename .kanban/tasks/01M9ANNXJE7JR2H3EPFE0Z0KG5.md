---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9anvezab57dmhv9cmd9g1rw
  text: '2026-12-08: WAITS FOR THE USER. The text a person sees ("on another Mac (<display name>)" and the one-call hint) is a user decision under the coordinator''s rule. The state, the record and the non-firing can be built; the visible text cannot be built until the user answers.'
  timestamp: 2026-12-08T11:15:36.042100+00:00
- actor: claude-code
  id: 01m9aqeypxkkzzra9m7wdhxtx2
  text: '2026-12-08: Picked up. The coordinator gave the accepted text: "on another Mac" (with "(<display name>)" when a name is known), behind one constant, with the one-call hint `edit schedule` with `machine: "this"`, in the same form as the `.unassigned` reason.'
  timestamp: 2026-12-08T11:43:43.325771+00:00
- actor: claude-code
  id: 01m9avskwwms0w7n2hy4ck3abc
  text: |-
    Research and implementation notes:
    - This package knows only the display name of THIS Mac (machineName of SchedulesTool/SchedulesGraph). No source of the display name of another Mac exists: the machine key is a hash. Thus the text is "on another Mac" with no name.
    - One constant: ScheduleState.otherMachineReason = "on another Mac, thus this Mac does not fire it. To fire it on this Mac, call edit schedule with this id and machine: \"this\"." (same form as unassignedReason). SchedulesToolText.onAnotherMac(id:) is removed; the tool and the endpoint `machine` field now show the constant.
    - ScheduleRunner.currentStates now gives a state for each catalog schedule through one switch on machine (own with record / nil -> unassigned / other -> otherMachine). No record is made for another machine (markPauses reads ownDefinitions only). startNow still gives notOnThisMachine.
    - Change feed: a reload that moves a schedule to another machine is now `changed` (it was `removed`). The filter `state:OTHER_MACHINE` works through the stateName metadata.
    - Golden Tests/Fixtures/schedules.graphql recorded with GRAPHQL_GOLDEN_RECORD=1: new enum value OTHER_MACHINE, and the `state` field text no longer says null for another Mac.
    - Red: 8 issues in 7 new/changed tests (state, reason, states list, change feed, tool state, filter, endpoint state, tool move text). Two guard tests (no next firing, no record) passed before the change.
  timestamp: 2026-12-08T12:59:27.004404+00:00
- actor: claude-code
  id: 01m9ayeate80eda1sakynm48ej
  text: |-
    ### implement — changed
    - evidence: commit 49909ae on worktree-agent-a76554fab10912949; 14 files — README.md, docc LoadingTheCatalog.md and ManagingSchedulesWithTheSchedulesTool.md, Schedule/ScheduleRunner.swift, Schedule/ScheduleState.swift, ScheduleGraph/SchedulesGraphSchema.swift, ScheduleGraph/SchedulesGraphTypes.swift, ScheduleTool/SchedulesTool.swift, ScheduleTool/SchedulesToolItems.swift, ScheduleTool/SchedulesToolText.swift, Tests/Fixtures/schedules.graphql, ScheduleRunnerTests.swift, SchedulesGraphTests.swift, SchedulesToolReadTests.swift. Full `swift test`: 1581 tests in 174 suites passed, 2 known issues (the KnownProblem self-tests that existed before), 0 source warnings.
    - next: /review
  timestamp: 2026-12-08T13:45:42.990918+00:00
- actor: claude-code
  id: 01m9ayvrvdtfd8ntw8g3g8091w
  text: '2026-12-08, coordinator: TWO texts. The `machine` field (for people) is exactly "on another Mac", and "on another Mac (<name>)" when the name is known (01M9AW4ZZM), with nothing more. The move hint is for a model only and must not be in a field that a UI shows. Until step 3 the tool line keeps today''s words. At step 3 the hint is in endpoint form (`update(input: { id, machine: "this" })`) and lives where the generated group guidance reads it (ask Extras where toolGuidance reads it from). Merge 49909ae after a rebase onto main, with the short `machine` text.'
  timestamp: 2026-12-08T13:53:03.341610+00:00
position_column: doing
position_ordinal: '8280'
title: 'Schedules: an "on another Mac" state (Status.otherMachine)'
---
From the host (ACPAgent lane G, 2c93147f). Today the runner shows only the schedules of this machine and the unassigned ones; a schedule whose `machine` is the hash of another Mac is not shown. Add `ScheduleState.Status.otherMachine` with a `machineReason` text, list these schedules in states, never fire them. Show the state in the schedules tool text and the schedules endpoint (S6 enum value + golden file). #schedule