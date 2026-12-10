# Managing schedules with the schedules group

List, show, add, edit, enable, disable, tag, start and trash the schedules of
the user layer and the project layers with the GraphQL group `schedules`.

## Overview

A schedule is a file: `<layer>/schedules/<id>/SCHEDULE.md` (see
<doc:LoadingTheCatalog>). ``SchedulesTool`` has the operations on
these files, and shows the state of each schedule on this Mac, which the one
``ScheduleRunner`` of the process keeps.

``SchedulesTool`` is not a model tool (step 5 of the tool plan). Each
operation is in GraphQL only (`exposure: .graphQL`), thus the model view is
empty: `hasModelOperations` of ``SchedulesTool/operationTool`` is `false`. A
model reaches the schedules with the `graphql` tool, in the group
`schedules`. A host mounts the group, not a tool, and
``SchedulesTool/perform(_:)`` runs each operation of a field. The payloads in
this article are the payloads of that call.

A host makes the operations for each session:

```swift
let schedules = try SchedulesTool.make(
    runner: scheduleRunner, machineName: computerName, sessionFolder: sessionFolder)
```

The host passes three values:

- `runner`: the one ``ScheduleRunner`` of the process. It gives the registry of
  the schedules, the id of this Mac (``ScheduleRunner/machine``), the clock,
  and the state of each schedule.
- `machineName`: the display name of this Mac, for example its computer name.
  Each answer shows it in place of the id of the Mac.
- `sessionFolder`: the folder of the session, or `nil`. `add schedule` gives
  it as the `folder` of a new schedule of the user layer, when the call has no
  folder of its own session.

### The operations

| Operation | Aliases | Facts |
| --- | --- | --- |
| `list schedules` | `all` | `read` |
| `show schedule` | `get`, `read`, `fetch` | `read` |
| `search schedules` | `find` | `read` |
| `list diagnostics` | | `read` |
| `add schedule` | `create`, `new` | `change` |
| `edit schedule` | `update`, `change` | `change` |
| `trash schedule` | `remove`, `delete`, `rm`, `del`, `cancel` | `change` |
| `restore schedule` | `untrash`, `putBack` | `change` |
| `empty trash` | | `delete` |
| `enable schedule` | `resume` | `change` |
| `disable schedule` | `pause` | `change` |
| `tag schedule` | `label` | `change` |
| `untag schedule` | `unlabel` | `change` |
| `start schedule` | `run` | `delegate` |

The alias table is ``SchedulesTool``'s own: the catalog table of
FoundationModelsExtras with the Trash, and only the names that these
operations add.
`resume`, `pause`, `cancel` and `run` are the verbs of the old scheduled
tasks; `find` is the search alias of Extras. A call with no `op` runs no
operation.

### Lists and pages

`list schedules` gives pages of 10 with `limit` and `cursor`. Its `filter`
is a query of the one query syntax of the metadata registry, and
`filter: "is:trashed"` lists the Trash. `show schedule` with no id gives the
first page of `list schedules`, and a blank id gives the one corrective of a
blank id. `search schedules` ranks the schedules that loaded; the Trash is not
in the search.

### The state on this Mac

Each line of `list schedules`, and `show schedule`, give the state of the
scheduler of this Mac: `ACTIVE`, `PAUSED`, `ENDED`, `UNASSIGNED` or
`OTHER_MACHINE`, and
`show schedule` adds `endReason`, `nextFiring`, `lastFiring`, `lastResult`,
`runCount`, `skippedCount` and `missedCount`.

One Mac fires a schedule: the Mac of its `machine` key. No answer shows the
id of a Mac:

- A schedule of this Mac shows `on <name> (this Mac)`.
- A schedule of another Mac has the state `OTHER_MACHINE` and shows
  `on another Mac (<name>)`, or `on another Mac` when no source names that
  Mac, with the one call that moves it here: `edit schedule` with its id and
  `machine: "this"`.
- A schedule with no `machine` shows why no Mac fires it, with the same call.

### The word this, and the id of another Mac

`machine: "this"` is the one word for this Mac: the tool writes the id of
this Mac in its place. `add schedule` with no `machine` gives this Mac too. To
move a schedule to another Mac, give the id of a Mac of the query `machines`
of the group `schedules`. A model cannot know the id of a Mac, thus the tool
refuses each other value, and the correction names `machines`. A file never
holds the word: a hand-written `machine: this` does not load, and its
diagnostic says to call `edit schedule` with `machine: "this"`.

Each write of `machine` also writes `machineName`, the display name of the
target Mac, so that each Mac can show it. An id whose Mac no source names
removes `machineName`, and an edit that removes `machine` removes
`machineName` too. The id stays an opaque hash. A move does not cancel a run
that works: the run goes on to its end on the old Mac.

### Adding and editing

`add schedule` takes the id of the new folder, `schedule`, `prompt`, and the
other keys of a schedule file. From a session, the defaults are this Mac, the
user layer (`layer`), and the folder of the session as the `folder` of a
schedule of the user layer. A schedule of a project layer starts in its
project folder, thus it gets no folder. `notify` is optional.

`edit schedule` changes the given keys, and `removing` removes keys: each key
of a schedule file but `schedule`, and no key that the same edit gives a
value. An edit never enables a schedule by itself: give `enabled: true`.

### Enabling an ended schedule

`enable schedule` refuses an ended schedule with a corrective that says why,
and which edit makes it active again. The scheduler of this Mac decides the
end from its record, thus a reached `count` refuses the enable too.

### Starting now

`start schedule` fires a schedule of this Mac one time now, through the
firing seam of the host (``ScheduleFiringStarter``), also when it is paused.
The firing counts in `runCount`, and the schedule does not move. A schedule of
another Mac, an ended schedule, and a schedule whose run works now start
nothing.

### A firing cannot ask a person

A firing runs with no person to watch it (decision of the user,
2026-12-08). The host opens the root session of each firing as a headless
session: the run has no tool that asks a person a question, and a tool that
asks for input gets the cancel answer at once. Write the prompt of a schedule
so that the agent can finish with no answer from a person.

### A file that did not load

A schedule file that did not load does not vanish. `list schedules` keeps a
line for it: `- <id>: this file did not load, because <reason>.`, with the
file, and `show schedule` with its id gives the same reason. `list diagnostics`
gives each finding of the schedule files, also of a file that did not load,
in pages.

### The Trash

`trash schedule` moves the folder to the Trash of its layer; the record of
the schedule on this Mac stays. `restore schedule` puts it back, and its
record starts new: the firings of the time in the Trash do not run.
`empty trash` deletes the schedules in the Trash for good, and their records.

### The endpoint

``SchedulesGraph`` is the GraphQL endpoint of the schedules. A host makes one
for its one ``ScheduleRunner`` with
``SchedulesGraph/init(runner:machineName:)`` and keeps it. Each verb of the
tool is a field of the endpoint with the same parameters and the same work: the queries `schedules`, `schedule(id:)`, `searchSchedules` and
`diagnostics`, and the mutations `addSchedule`, `updateSchedule`,
`trashSchedule`, `restoreSchedule`, `emptyTrash` and `startSchedule`.
A document is strict: the endpoint rewrites no name, and the aliases of the
tool are not names of the endpoint. A wrong field, argument or `input` field
fails with `GRAPHQL_VALIDATION_FAILED`, and `extensions.correction` offers the
real name, for example `startSchedule` for `runSchedule`, `cursor` for
`scheduleCursor`, and `after` for `since`.
`updateSchedule` with `enabled` alone enables or pauses a schedule, and
`addTags` and `removeTags` tag and untag it. `cursor` and `changes(after:)`
give one change for each change of a schedule file, of its tags, of its
diagnostics, or of its state on this Mac.
`machines` gives the Macs of the user, this Mac first: this Mac, each Mac of a
machines file of the user layer (`<user layer root>/_machines/<id>.json`, which
the scheduler of each Mac writes at its start), and each Mac that a schedule
file names. Each `Machine` has its `id`, its `name`, `isThisMac` and
`lastSeen`. `Schedule.onMachine` gives the Mac of one schedule. The tool has
no operation for `machines`: only the endpoint has it.
`searchSchedules` takes an optional `filter` that keeps only the matches that
pass each of its terms. `search schedules` of the tool has no `filter` yet.

The operations that the host makes with its endpoint,
``SchedulesTool/make(runner:machineName:sessionFolder:graph:)``, give the
group `schedules` of the one schema of a host in `graphQLGroups`
(``SchedulesGraph/catalogGroup``). The standard fields of the group delegate
to the root fields of the endpoint, and `start` delegates to `startSchedule`.
The feed is `schedulesChanged`. With no endpoint, they give no group. A host
that composes its one schema before a session exists uses
``SchedulesGraph/schemaOnlyGroup()``, which needs no scheduler.

## Topics

### The operations

- ``SchedulesTool``
- ``SchedulesToolContext``

### The endpoint

- ``SchedulesGraph``
