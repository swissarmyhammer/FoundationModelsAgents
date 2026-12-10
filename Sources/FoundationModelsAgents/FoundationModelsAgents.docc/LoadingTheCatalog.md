# Loading the catalog

Make an agent registry over the layers, load it, and read its catalog.

## Overview

``AgentRegistry`` keeps the catalog of the agent folders. Its layers are, from
the lowest precedence to the highest:

```
marketplace[0] < … < marketplace[n] < defaults < user < project
```

The local layers come from the `DotfolderStack` of the host, in the order of
the stack. No layer goes between two local layers. The marketplace layers come
from `MarketplaceLayerProviding.marketplaceLayers()`. A host that wants
`~/.claude` appends a local layer. A host with a root settings folder gives it
as one local layer (see "The root settings folder" below).

An agent is a child folder of the `agents/` folder of a layer that holds
`AGENT.md`: `agents/<name>/AGENT.md`. The folder name is the id of the agent,
and the other files of the folder are the resources of the agent.
``AgentDefinition/folderURL`` gives the folder of the winning layer. The
highest layer that holds the `AGENT.md` of an id wins it, and each lower copy
gives an advisory. A local copy wins over a marketplace copy.

A `.md` file directly in `agents/` has the old format. It gives no agent. Each
such file gives one warning: "the file 'agents/<name>.md' has the old agent
format and does not load; move it to 'agents/<name>/AGENT.md'".

### The agent folder form

Each local layer also holds its agents in the agent folder form, with no
`agents/` level. A marketplace layer does not: it holds its agents in
`agents/` only. For a marketplace that is a local folder, the agents are in
`<folder>/agents`, or in `<folder>/<path>/agents` when the source has a `path`.
They use the partials of the `_partials` folder beside `agents`. The registry
does not read `<folder>/skills/agents`.

```
<root>/
  AGENT.md                    the default agent, with the id `default`
  _partials/house-rules.md    the partials of the agents of this layer
  _skills/                    a settings folder: not an agent
  skills/                     a settings folder with a reserved id: not an agent
  schedules/                  the schedules of this layer: not an agent
  helper/AGENT.md             the agent `helper`
  helper/checklist.md         a resource of `helper`
```

- Each `<root>/<name>/AGENT.md` is one agent. The folder name is the id.
- A child folder of the layer root whose name is not a valid id, for example
  `_skills/`, `_rules/`, `_partials/`, or `.git/`, is not an agent. It gives no
  agent and no diagnostic. A child folder with a reserved id, `skills/`,
  `profiles/`, or `schedules/`, is a settings folder too, also when it holds an
  `AGENT.md`. A
  child folder with no `AGENT.md` and no placeholder, for example `agents/`,
  is not an agent either.
- In one layer, `<root>/<name>/AGENT.md` wins over
  `<root>/agents/<name>/AGENT.md`, and the hidden copy gives the hidden-copy
  advisory.
- `<root>/AGENT.md` is the default agent. Its id is always `default`
  (``AgentCatalog/defaultAgentID``), thus the precedence of the layers applies
  to it. Its `name` key is a display name, and the rule table does not compare
  it with the id. Each other rule applies. Its ``AgentDefinition/folderURL`` is
  `<root>`, and its resources are the files of `<root>` other than `AGENT.md`,
  `_partials/`, and the agent folders.
- ``AgentCatalog/defaultAgent`` gives the agent `default`, or `nil`. A host
  starts its root session from it when it is present, and uses its own
  instructions when it is `nil`.
  ``AgentRunner/defaultAgentInstructions()`` gives the rendered body and the
  rendered `skills:` preload of the default agent, with no run. `$ARGUMENTS`
  renders as empty text. ``AgentRunner/sessionAgentInstructions(for:)`` gives
  the same ``SessionAgentInstructions`` for any agent.
- ``AgentRegistry/rootAgent(in:id:)`` reads only the root `AGENT.md` of one
  folder, with no catalog, as a local layer with the source `project`. A
  folder with an `AGENT.md` at its root is an agent. The definition gets the
  id of the call, `default` when the call gives no id. A folder with no
  `AGENT.md` gives no definition and no diagnostic. A file that is not valid,
  a placeholder, and an id that is not valid give no definition and their
  diagnostics.
- The default agent is never model-visible and never a slash command, whatever
  its frontmatter says: it is the main session, and the main session must not
  give its task to a copy of itself.
- Each body renders with the `templateContext` of the registry, the same
  context that the host gives its `SkillsRegistry`. Thus a body can gate a
  section with `{% if tools.kanban.enabled %}`. A host that knows the tool
  selection of an agent gives its own values for the main session with
  ``AgentRunner/sessionAgentInstructions(for:templateContext:)``. For a run,
  ``AgentEnvironment/runTemplateContext`` gives the values from the definition
  and the resolved tools of the run, for its body, its `skills:` preload, and
  its `skills` tool.
- When `<root>/AGENT.md` and `<root>/default/AGENT.md` are in the same layer,
  the root file wins, and the subfolder gives one warning. A `default` agent
  in a higher layer, for example `agents/default/AGENT.md` of the project,
  wins over the root file, with the hidden-copy advisory.
- An include of `<root>/<name>/AGENT.md` walks from `<name>/_partials/` to
  `_partials/` of `<root>`. The default agent uses `_partials/` of `<root>`. An
  agent of the agent folder form reads the partials of its own layer only. An
  agent of the dotfolder form reads the partials of each local layer, thus
  also `_partials/` of the root of a lower local layer.
- A layer root that does not exist, for example when the sync service is off,
  gives no agent and no diagnostic.
- The `description` rule is the same as for each other agent: an absent
  description is a warning, and the agent is not in
  ``AgentCatalog/modelVisible``. Thus a model can select only an agent with a
  description.
- An agent of the agent folder form never works in its own folder by default.
  A run that names no working folder works in the folder of its creator, the
  session that starts the run: the folder of the parent run, or
  ``AgentEnvironment/workingDirectory`` for a host. A slash-command run names
  the folder of the session that runs the command, thus it works in that
  folder. A host that wants a run in the folder of the agent gives
  ``AgentDefinition/folderURL`` as the working folder. See "The working folder
  of a run" in <doc:RunningAnAgent>.

A sync service can keep a file that is not local yet. Only the exact name
`AGENT.md` is an agent document. A conflict copy, for example `AGENT 2.md`, is
a resource and does not change the agent. Each of these gives one `skip`,
"the agent document is not local yet", with the URL of the file, and never
fails the catalog:

- A placeholder `.AGENT.md.<suffix>`, with a suffix that is not empty, in
  place of `<root>/AGENT.md` or `<root>/<name>/AGENT.md`.
- An `AGENT.md` of the agent folder form that the build cannot read as text.

The host starts the download, and the next build loads the file. A sync
service keeps each folder and writes a placeholder only in place of a file.
Thus a different hidden file is a resource. For example, `.env.local` in
`<root>` gives no agent `env`, no diagnostic, and does not hide an agent `env`
of a lower layer.

The build reads each document of the agent folder form in a coordinated read
(`NSFileCoordinator`), thus a sync service can give the current file. The
kind of the document decides this, not the layer. A coordinated read that
fails gives one `skip` with the cause of the failure: "the coordinated read of
the agent document failed", then the description of the error.

### The root settings folder

The package holds no code of a sync service. A host that keeps a root settings
folder, for example a folder that a sync service keeps on each device of the
user, gives its URL as one layer of the stack. The `user` layer is the usual
place, below the `project` layer of the folder of the session, which wins:

```swift
let agents = AgentRegistry(layers: [
    DotfolderStack.Layer(source: .user, root: rootSettingsFolder),
    DotfolderStack.Layer(source: .project, root: workingDirectory.appendingPathComponent(".agents")),
], watchService: watchService)
```

`watchService` is the one `DotfolderWatchService` of the host, over the one
`FolderWatcher` of the process. With no service, the registry does not watch
its layers.

A host with no root settings folder, for example a command line, uses
`DotfolderStack(name:workingDirectory:)`. Its user layer is the XDG folder
`~/.config/<name>/`, and its agents are `agents/<name>/AGENT.md`.

### Make the registry, then load it

An init of ``AgentRegistry`` stores its inputs and reads no file. The registry
reads the files in ``AgentRegistry/load()`` and in ``AgentRegistry/reload()``.
Both are `async throws`. This design shows the I/O at the call site: a reader
of the code sees where the registry reads the files.

```swift
let agents = AgentRegistry(marketplaces: market, stack: stack,
                           variables: ["project": "acme"], watchService: watchService)
await market.start()
try await agents.load()          // reads the files; after market.start()
let catalog = agents.catalog()   // no I/O
```

Call `load()` one time, after `market.start()`. Before the first `load()`,
``AgentRegistry/catalog()`` gives an empty catalog, and
``AgentRegistry/marketplaceLayers`` and ``AgentRegistry/layers`` are empty.
``AgentRegistry/isLoaded`` is `false` until the first `load()` or `reload()`
that does not throw.
`catalog()` does no I/O. It gives the catalog of the last build.

### Reload

Agent files change while the host runs. Thus ``AgentRegistry/reload()`` is a
normal path, and it does the same build as `load()` again. The registry also
reloads by itself:

- It follows each `layerUpdates` value of the marketplace provider.
- With a `watchService`, the registry watches each local layer root through
  that service. For a marketplace that is a local folder, it watches only
  `agents` and `_partials`. Thus a change in `.git` gives no reload.

A change that a sync service makes from a different device is a file change in
the layer, thus the watch sees it. When a placeholder becomes the full
`AGENT.md`, the sync service renames or writes a file in the folder, and the
watch sees that too. A host that gets a change notification of its own, for
example from a metadata query, calls ``AgentRegistry/reload()``.

A host that keeps a registry but does not use it, for example the registry of
a closed session, calls ``AgentRegistry/stopWatching()``. The call stops the
watcher and the follow of the `layerUpdates` values. `catalog()` then gives the
last catalog. A later `reload()` still reads the files, but it does not start
the watcher again.

The build runs outside the lock, and the new catalog replaces the old catalog
in one step. A `catalog()` call during a reload gives the previous catalog. A
caller that holds a catalog keeps a value that does not change. A run in
operation keeps its definition.

``AgentRegistry/onReload`` publishes each new catalog, also the catalog of
`load()`. Each access to it is a new subscription, thus subscribe before the
change:

```swift
for await catalog in agents.onReload {
    let report = AgentReloadReport(catalog: catalog, marketplaceLayers: agents.marketplaceLayers)
    report.lines.forEach { line in log(line) }
}
```

### Writes of the agents tool

The `add agent`, `edit agent`, `trash agent`, `restore agent`, `empty trash`,
`enable agent`, and `disable agent` operations of the `agents` tool write into the local layers of the registry: the user layer or the
project layer (``AgentWriteLayer``). With no `layer`, an add writes the user
layer, and each other write goes to the highest of the two layers that holds
the agent. A
`.defaults` layer and a marketplace layer are read-only. The registry
reloads after each write, thus the next `catalog()` holds the change, and
``AgentRegistry/onReload`` publishes the new catalog. See "Writing agents"
in <doc:DelegatingWithTheAgentsTool>.

### Read the catalog

``AgentCatalog`` gives:

- ``AgentCatalog/definitions``: each ``AgentDefinition``, sorted by id.
- ``AgentCatalog/diagnostics``: each ``AgentDiagnostic``, with its severity
  (`advisory`, `warning`, or `skip`), the agent name when it is known, and its
  provenance. The `agents` endpoint and the `agents` tool name these severities
  `ADVISORY`, `WARNING`, and `ERROR`. A `skip` is an agent that does not load, or
  an agent whose body has a template that does not parse
  (``AgentDiagnostic/Code/failedRender``).
- ``AgentCatalog/tags(of:)``: the tags of an agent: those of its file, then
  those of its entry in the facts file `agents.facts.yaml` of the user layer
  (``AgentDefinition/fileTags`` is the part of the file).
- ``AgentCatalog/listing``: one ``AgentListing`` for each definition.
- ``AgentCatalog/defaultAgent``: the agent `default`, or `nil`.
- ``AgentCatalog/modelVisible``: the agents that a model can start. An agent is
  model-visible when its description is valid and
  `disable-model-invocation` is not `true`.
- ``AgentCatalog/userInvocable``: the agents that are slash commands. An agent
  is user-invocable when `user-invocable` is not `false`.
- ``AgentCatalog/sessionAgent(named:)``: the one rule for the agent of a root
  session, for a host session and for a firing of a schedule. The id `default`
  is never refused: it gives ``AgentCatalog/defaultAgent``, or `nil` for the
  built-in default agent of the host. Another id must name an agent that is
  on and user-invocable. Otherwise the call throws a ``SessionAgentRefusal``
  with the cause (unknown, off, or not user-invocable). It is a two-part
  error: its `message` is the text for a person, and its `correction` is the
  text for a model, with the agents that a session can start.

An agent whose winning copy has `enabled: false` is off. It is in
``AgentCatalog/definitions`` with ``AgentDefinition/isEnabled`` `false`, and
`list agents` shows it with `(enabled: false)`. A search with `enabled:true`
does not give it, and it is not in the slash commands, and `start agent` and a firing of a schedule give an error
whose correction tells the model to turn it on with `update(input: {id: "<name>", enabled: true})` in the group `agents`. ``AgentCatalog/defaultAgent`` is `nil` when the default
agent is off. One `advisory` diagnostic tells that the agent is turned off.
`FrontmatterEnablement` of FoundationModelsExtras reads the key: a value that is
not `true` or `false` also turns the agent off, and a `warning` gives the
reason. The scan applies the key after its own shadowing: the
nearest copy wins, and when it is off, the agent is off. A farther copy does
not come back. Thus a nearer `AGENT.md` with only `enabled: false` in its
frontmatter turns off an agent of a marketplace. A change of `enabled` reloads
the catalog like each other change of a file, and the `agents` tool posts its
catalog-change notice.

A bad agent does not stop a good agent next to it. An `AGENT.md` with no
frontmatter, or a folder in `agents/` with a name that is not a valid id, is a
skip. A `name` that is not equal to the folder name, or an absent description,
is a warning.

The registry does not match the `model` key to a slot, because the registry has
no profile. ``AgentRunner/catalog()`` gives the catalog with the model warnings
and the tool warnings of each agent.

### The schedules

A local layer with the source `user` or `project` (``AgentWriteLayer``) also
holds schedules. A schedule is one folder in the `schedules/` folder of the
layer: `<root>/schedules/<id>/SCHEDULE.md`. The folder name is the id, with
the id rule of an agent folder. A `defaults` layer and a marketplace layer
hold no schedules.

The operations of ``SchedulesTool``, in the group `schedules`, and the
`schedules` endpoint (``SchedulesGraph``) manage the schedules (see
<doc:ManagingSchedulesWithTheSchedulesTool>). The `agents` tool and the
`agents` endpoint have no schedule operation and no schedule field: an op of
the tool with the noun `schedule` gets the corrective that names the group
`schedules`, and a schedule field of the endpoint is an unknown field.

```markdown
---
title: Daily report
schedule: "0 9 * * 1-5"
scheduleText: every weekday at 9
timeZone: Europe/Paris
agent: reporter
tags: [report]
---

Write the daily report of the open tasks.
```

The body is the prompt of each firing, and it must hold text. The keys are:

- `schedule`: when the schedule fires. The key is required. Its value is a
  direct form of ``AgentScheduleSpec``: a five-field cron text, an ISO 8601
  time, or `every N unit`. A text in English does not load: the English text
  goes in `scheduleText`, and its direct form in `schedule`.
- `scheduleText`: the English text that a model read into `schedule`.
- `title`: the name to show.
- `timeZone`: the IANA name of the time zone. The default is the current time
  zone.
- `agent`: the id of the agent of each firing. The default is the agent
  `default` (``AgentCatalog/defaultAgentID``).
- `until`: an ISO 8601 date and time after which the schedule does not fire.
- `count`: the most firings, 1 or more.
- `enabled`: `false` turns the schedule off, with the rule of the agents.
- `tags`: a list of text, or one comma-separated text.
- `folder`: the folder that a firing of a schedule of the user layer starts
  in: an absolute path, or a path that starts with `~`. A schedule of a
  project layer starts in its project folder, thus its `folder` key is
  ignored, with an advisory.
- `machine`: the id of the one Mac that fires the schedule. The value is an
  opaque id that the host gives: a hash of the hardware id of the Mac. It is
  never a computer name or a plain hardware id, because a schedule of a
  project layer can go into git. The computer name is a display name only.
  The word `this` is the word of the schedule operations, not an id: a file
  with `machine: this` does not load, and its skip says to call
  `edit schedule` with `machine: "this"`, which writes the id of this Mac.
- `notify`: the id of a session that also gets the result of each firing as
  mail.

The file holds the definition only. The state of a schedule, for example its
next firing, is not in the file.

The registry reads the schedules in each build. ``AgentRegistry/scheduleCatalog()``
gives the ``ScheduleCatalog`` of the last build, and an empty catalog before
the first `load()`. ``ScheduleCatalog/definitions`` gives each
``ScheduleDefinition``, sorted by id, and ``ScheduleCatalog/definition(named:)``
finds one by id. The precedence of the layers is the precedence of the agents:
the highest layer that holds an id wins it, and each lower copy gives a
hidden-copy advisory.

``ScheduleCatalog/tags(of:)`` gives the effective tags of a schedule: the tags
of its `SCHEDULE.md`, then the tags of its entry in `schedules.facts.yaml` of
the user layer, once each (the tags design of FoundationModelsExtras). Each
schedule is in a writable layer, thus its file holds `enabled`: a facts entry
with `enabled` gives the advisory `IGNORED_FACTS_ENABLED`. An entry of an id
that is no schedule gives `FACTS_ORPHAN`, and a facts file that does not parse
gives `FACTS_INVALID`. A schedule that did not load is not an orphan.

``ScheduleCatalog/diagnostics`` gives each ``ScheduleDiagnostic``. A bad
schedule does not stop a good schedule next to it. A schedule fires with no
person to watch it, thus each value that does not read is a `skip`, and the
schedule does not load: a value of the wrong type, an absent `schedule`, a
`schedule` that is not a direct form, an unknown time zone, an `until` that is
not a date, a `count` below 1, an `agent` that is not an id, a `folder` that is
not an absolute path, a `notify` that is not a session id, and an empty body.
An unknown key is an advisory. `enabled: false` is an advisory, and a value of
`enabled` that is not `true` or `false` is a warning: with those, the schedule
loads, and ``ScheduleDefinition/isEnabled`` is `false` for an off schedule.
A one-time schedule whose time is past still loads: the read has no clock.

The decode of the frontmatter is the decode of an agent file. A text that does
not parse gets one colon retry: an unquoted `title` or `scheduleText` value
with a `: ` goes in quotes, and a retry that succeeds gives a decode-note
advisory. A frontmatter that still does not decode gives a decode-failure
advisory, then the skip. Each skip names the file in its provenance, and its
message names the key and the bad value. An `until` that is a date with no
time gets a correct example of the same day, for example
`2027-01-01T00:00:00Z`.

#### The writes of a schedule

`ScheduleWriter` adds, edits, turns on, turns off, tags, untags, and moves to
the Trash one schedule file. An add is a coordinated write, as in
`AgentWriter` (`NSFileCoordinator`), and a move to the Trash is one rename of
the shared Trash of Extras (`LayerTrash`). Each other write is ONE call of the
shared write of Extras, `CatalogTags.write` (`docs/SHARED-SURFACES.md` of
FoundationModelsExtras, section "Tags"), also with no tag change: the key
changes, the prompt and the tags in one line edit of the `SCHEDULE.md`. An
added tag goes to the top-level key `tags`, and the same tag leaves the entry
of the schedule in the facts file `schedules.facts.yaml` of the user layer. A
removed tag goes from the file and from that entry. Two tags are the same tag
when their `TagKey` is the same. An empty tag gives `INVALID_TAGS`, a
frontmatter that the line edit refuses gives `UNEDITABLE_FILE`, and a failed
write gives `FILE_FAILED` (`ScheduleWriterError`). A write goes only to a layer with the source `user` or
`project`; a `defaults` layer and a marketplace layer never get a write. An
add goes to the layer that the call names, and to the user layer by default.
Each other write goes to the layer that the call names, or else to the layer
of the highest precedence that holds the schedule. The caller gives the id
of a new schedule, as for `add agent`.

An edit changes only the lines of each changed key, with the one line edit
of Extras (`FrontmatterLineEdit`), which the agent writes use too. Each
other byte of the file stays: the
other keys, their order, the comments, and the form of each other value; a
comment at the end of a changed key line also stays. A text is written
plain when YAML reads the plain form back as the same text, and else in
double quotes. A new `tags` list is written in the block form, and a `tags`
list of the file keeps its form. The edit never writes the frontmatter
again from its parsed form, because that loses each comment. Thus a
frontmatter that the edit cannot change by its lines is refused, and no
file changes: a frontmatter in the flow form, such as `{a: 1}`, and a
frontmatter that the reader reads only after its colon retry. The
corrective tells what to correct, and names each line that must have its
value in double quotes. An edit of a file with no frontmatter adds it: the
fences and the keys of the edit go before the text, and the text stays as
the prompt. The edit of an agent does the same. The schedule reader then
reads the new file: a write that gives the file a new diagnostic is
refused, except the off advisory of a disable.

The writer has no clock: each write that checks a time takes the current
time as a parameter. A `schedule` is written in its normalized form, and a
one-time `schedule` must be later than the current time. An `until` must be
later than the current time, and is written with the offset of the time zone
of the schedule. A schedule whose file shows an end, a one-time `schedule` or
an `until` that is past, cannot be turned on: the corrective tells why, and
that an edit of `until`, `count` or `schedule` makes it active again. The end
of a `count` needs the run count of each machine, which the file does not
hold: the ``ScheduleRecord`` of a machine holds it. The corrective says that
the file shows the end, and that the scheduler of each Mac decides the end
from its own record: for example, a firing that was missed before `until`
still fires one time at the start.

#### The scheduler and the state of a schedule

``ScheduleRunner`` is the one scheduler of a process. A host makes one runner
over the registry of the user layer and the open project layers, with the id
of this machine, a ``ScheduleStateStore`` and a ``ScheduleFiringStarter``, and
calls ``ScheduleRunner/start()`` after the first `load()` of the registry.

```swift
let runner = ScheduleRunner(
    registry: agents, machine: machineID, machineName: computerName, store: stateStore,
    starter: firingStarter)
try await runner.start()
```

- The runner reads ``AgentRegistry/scheduleCatalog()`` at each pass, and makes
  one pass for each catalog of ``AgentRegistry/onReload``. Thus a reload adds,
  changes and drops schedules.
- At ``ScheduleRunner/start()``, the runner writes the machines file of this
  Mac: `<user layer root>/_machines/<id>.json`, which holds
  `{ "name": "<machineName>" }`, with an atomic write. Each Mac writes only its
  own file, and the sync of the user layer gives each Mac the files of the
  other Macs. A write that fails writes a log record, and the runner starts.
- The runner fires only a schedule whose `machine` key is the id of this
  machine. A schedule with no `machine` key fires on no machine: its state is
  `unassigned`, and ``ScheduleState/machineReason`` names the one call that
  fires it on this Mac: `edit schedule` with its id and `machine: "this"`. A
  schedule whose `machine` key is another machine does not fire here, and the
  runner keeps no record of it: its state is `otherMachine`, and its
  ``ScheduleState/machineReason`` is `on another Mac`, with no hint for a
  model, because a user interface shows it. The text never shows the id of a
  Mac, which is opaque.
- `enabled: false` gives the state `paused`. A schedule ends when it ran its
  `count`, when its next firing is later than its `until` time, or when its
  one time fired. An end wins over `enabled: false`.
- The run of each firing starts through the ``ScheduleFiringStarter`` of the
  host, which starts a new root session in the folder of the schedule. A
  firing that is due while the run of the previous firing works is skipped,
  and counted.
- One timer waits for the earliest next firing on the clock seam
  (``AgentScheduleClock``), and at most one minute at a time, thus a change
  of the system clock is seen.
- ``ScheduleRunner/changes`` gives the ids of the schedules whose state
  changed, for each pass and each end of a run.
- The runner writes one log record for each start, failed start, skip, miss
  and end of a schedule, with the schedule id, the firing number and the
  reason. No record holds the prompt of a schedule or the result of a run.

A host gives ``ScheduleSessionStarter`` as the starter, and implements only
``ScheduleSessionHost``: it opens a new root session, and it mails a session
that is open. The starter does the other steps of each firing:

```swift
let starter = ScheduleSessionStarter(registry: agents, host: sessionHost)
let runner = ScheduleRunner(
    registry: agents, machine: machineID, machineName: computerName, store: stateStore, starter: starter)
```

- It reads the agent of the schedule from the current catalog with
  ``AgentCatalog/sessionAgent(named:)``. An unknown agent, an agent that is
  off and an agent that is not user-invocable start no run, with the
  corrective of the refusal, and the host opens no session. A schedule of the
  default agent always fires: when no layer gives an agent `default` that is
  on, ``ScheduleSessionRequest/agent`` is `nil`, and the host uses its
  built-in default agent, as for a new session.
- It gives the session the `title` of the schedule, or its id when the
  schedule has no title (``ScheduleSessionRequest/title``).
- It applies the folder rule (``ScheduleDefinition/firingFolder``). A schedule
  of a project layer starts in its project folder: the folder that holds the
  layer root `.agents/`. A schedule of the user layer starts in its `folder`.
  With no `folder`, the rule gives ``ScheduleFiringFolder/newFolder``, and the
  host makes a new empty folder for the schedule in its app container. This
  package does not make that folder and does not set its path.
- When the schedule has a `notify` session, the starter mails it the result
  of the run, or the reason that no run started, under the line
  `Schedule "<title>" (<id>), firing <n>, agent <agent>:`. The host sends the
  mail only when that session is open. When it is not open, the starter
  writes one log record with the schedule id, the firing number and the
  session id. No record holds the prompt or the result.

The state of a schedule on this machine is a record of what occurred, not a
cache. The host stores one ``ScheduleRecord`` for each schedule of this
machine, by id, through its ``ScheduleStateStore``, out of the synced files.
The record holds the stored fields: the first sight (`created`), the last
firing, the last result, the live run, the run count, the skipped count, the
missed count, and the times of the last pause and resume on this machine.
``ScheduleState`` reads the definition and the record together, and derives
the state, the end reason and the next firing, which are never stored. The
next firing is the first firing after the last firing, the resume and the
first sight. Thus a resumed schedule does not run the firings of its pause.

The Trash of a schedule: `ScheduleWriter.trash(id:layer:at:)` moves
`<layer root>/schedules/<id>/` to `<layer root>/.trash/schedules/<trash id>/`
by one rename, `restore(id:trashID:layer:)` puts it back, and
`emptyTrash(ids:layer:)` deletes it for good. The record stays while the file
is in the Trash. After an empty of the Trash, the caller calls
``ScheduleRunner/forgetRecords(of:)``, which deletes the record of each id that
no live schedule has, with ``ScheduleStateStore/delete(_:)``. After a restore,
the caller calls ``ScheduleRunner/renewRecord(of:)``: the restored file starts
a new record, thus the firings of the time in the Trash do not run.

At ``ScheduleRunner/start()``, the runner reads the records of the last
process. A firing that was due while the process was down fires one time at
the start, also after several missed firings, and the missed count counts
the other firings of the gap. The run of a firing does not outlive its
process, thus the start clears the live run of each record. The last result
of that schedule then says that the result of the run was not recorded;
``ScheduleRunner/stop()`` writes the same text for each run that works at the
stop.
