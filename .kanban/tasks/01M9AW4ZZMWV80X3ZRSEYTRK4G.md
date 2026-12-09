---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9aw6xhkrp4a8ckna2khzrd2
  text: '2026-12-08, the coordinator ACCEPTED (e) one file for each Mac, `<user layer root>/machines/<hashed id>.json` with { "name" }, written with an atomic write; (f) `onMachine: Machine` on the schedule item; (g) ScheduleRunner gets `machineName`, and `start()` writes this Mac''s file (ACPAgent card pqkrxrw passes the name). Build both cards together after 01M9ANNXJE merges. Texts that a person sees go to the coordinator before the merge.'
  timestamp: 2026-12-08T13:06:42.867889+00:00
- actor: claude-code
  id: 01m9aw7sj1by2yzjyfd3zggcpx
  text: '2026-12-08: added for the TestudoApp picker (^pkpewq1): `Machine.lastSeen: DateTime`, the modification time of that Mac''s own machines file, or null for a Mac known only from a schedule file. Sent to the coordinator under the 15-minute rule. The label of a Mac with no name is the user''s text.'
  timestamp: 2026-12-08T13:07:11.553958+00:00
depends_on:
- 01M9ANNXJE7JR2H3EPFE0Z0KG5
position_column: done
position_ordinal: ffe080
title: 'Move a schedule to any Mac: machineName key, `machines` query, move by id, live run kept'
---
User decision 2026-12-08 (through the coordinator): a schedule moves to another Mac or to this Mac; a picker lists ALL Macs of the user. GraphQL only, no tool operation.
(a) Each write of `machine` (tool edit/add, updateSchedule/addSchedule) also writes the display key `machineName` (display name of the target Mac; for "this" the host's machineName; for another id the name from `machines`). The id stays a hash. ScheduleFrontmatterField/ScheduleDefinition read `machineName` (display only; no rule on its value but text).
(b) Query `machines: [Machine!]!`, type Machine { id: ID!, name: String, isThisMac: Boolean! }: this Mac + the machines file (card for (e)) + each distinct machine/machineName pair of the readable schedule files; one entry per id (the machines file name wins, then the newest schedule file).
(c) `updateSchedule(input: { id, machine })` takes "this" or an id from `machines`; the corrective text names `machines`.
(d) A live run is not cancelled at a move (ScheduleRunner.markPauses only pauses the record); the otherMachine state text says the run that works goes to its end on the old Mac.
(f) The item gives the target for a picker: proposal `Schedule.onMachine: Machine` (null when unassigned) beside the display text `machine` (ask the coordinator; 15-minute rule).
Each text a person sees goes to the coordinator for the user before the merge. Depends on 01M9ANNXJE (otherMachine state). #schedule