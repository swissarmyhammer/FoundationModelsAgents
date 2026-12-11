# FoundationModelsAgents

[![CI](https://github.com/swissarmyhammer/FoundationModelsAgents/actions/workflows/ci.yml/badge.svg)](https://github.com/swissarmyhammer/FoundationModelsAgents/actions/workflows/ci.yml)
![Swift 6.2](https://img.shields.io/badge/Swift-6.2-orange.svg)
![Platform: macOS 27+](https://img.shields.io/badge/platform-macOS%2027%2B-lightgrey.svg)

[Claude Code-style sub-agents](https://code.claude.com/docs/en/sub-agents) for
[FoundationModels](https://developer.apple.com/documentation/foundationmodels):
load agent folders from a stack of folders and from marketplaces, and run each
agent in its own [FoundationModelsRouter](https://github.com/swissarmyhammer/FoundationModelsRouter)
session.

An agent run is a new Router session in the same process. The run gets a task,
works in the background with its own context and its own tools, and gives back
one final text when it ends. While the run works, it and its caller can send
messages to each other. The caller keeps its own context. The `agents` tool has
eighteen operations on agents and runs, and each one states its exposure
(`@Operation(exposure:)` of FoundationModelsExtras). A model sees six of them:
`search agents`, `start agent`, `check agent`, `cancel agent`, `send agent`,
and `send caller` (`send parent` is the same call). The other twelve are in
GraphQL only, in the group `agents`: `list agents`, `show agent`,
`add agent`, `edit agent`, `trash agent`, `restore agent`, `empty trash`,
`enable agent`, `disable agent`, `tag agent`, `untag agent`, and
`list diagnostics`. `OperationTool.perform(_:)` runs each operation, also an
operation in GraphQL only. The tool has no schedule operations: an op on a
schedule, for example `schedule agent`, gets the GraphQL-only text of Extras
for the matching schedule operation, here `add schedule`.
`add agent` and `edit agent` write an agent folder in the user layer or the
project layer, and the registry reloads after each write. With no `layer`, an
add writes the user layer, and an edit or a trash writes the project copy
first. `trash agent` (also `remove agent`) deletes nothing: it moves the agent
folder to the Trash of its layer, `<layer root>/.trash/agents/`, by one
rename. `restore agent` puts it back, `list agents` with the filter
`is:trashed` lists the Trash, and only `empty trash` deletes an agent for
good. `enable agent` and `disable agent` turn an agent on
and off, and `edit agent` with `enabled` does the same. `tag agent` and
`untag agent` change the tags of an agent. `show agent` gives the fields and the body of one
agent, also of an agent that cannot start. `show agents` and `show agent`
with no `id` give the first page of `list agents`. `list agents` gives pages of
10 with a cursor, and take a `filter` in the query syntax of the search.
`search agents` searches each agent that
`list agents` shows, and a small model picks the best matches, as the
`search skill` operation of the `skills` tool does. The answer comes in pages of 10.
`find` is the search verb of the catalog contract, thus `find agents` is the
same call as `search agents`, and `findAgents` of the endpoint names
`searchAgents`. `enabled:true` in the query keeps only the agents that can
start. The query syntax is in `QUERY.md` of FoundationModelsMetadataRegistry. An agent whose `tools` key
lists `Agent` gets each operation, thus agents can start agents. Each other
run that a `start agent` call started gets only `send agent` and
`send caller`.

The description of the `agents` tool lists the agents with their
descriptions. It tells the model to give an agent a whole unit of work (work
that needs many reads, a long output, or a loop of fixes and tests), to do a
task of one step itself, and to give the work to the agent whose description
matches it. The model puts the full task in the prompt, and tells an agent
that changes files to commit after each step that works. When the list is cut
or no listed agent matches, the model calls `search agents`. When no
agent matches after that, the model does the work itself. The description
names only the operations that the model has. The guidance of the group
`agents` (`GraphQLCatalogGroup.toolGuidance(operations:)` of Extras) tells
that the agents are managed through GraphQL. The tool of a run does not list,
start, or send a message to its own agent or run, thus a run cannot give its
own task to a new run of its own agent. The tool of a host session lists each
agent.

## The agent folder

An agent is one folder in an `agents/` folder: `agents/<name>/AGENT.md`. The
YAML frontmatter of `AGENT.md` gives the name, the description, the tools, the
model, and the other keys. The body is the system prompt. The folder name is
the id of the agent: `agents/code-reviewer/AGENT.md` is `code-reviewer`. The
other files of the folder are the resources of the agent, and
`AgentDefinition.folderURL` gives the folder. A `.md` file directly in
`agents/` has the old format: it gives no agent, and it gives one warning
that tells you to move it to `agents/<name>/AGENT.md`.

```markdown
---
name: code-reviewer
description: Reviews code for quality and best practices.
tools: Read, Grep
model: flash
skills: [review]
---

You are a code reviewer. Read the code and give specific feedback.
```

- A `name` that is absent or not equal to the folder name gives a warning.
  The agent loads, because the folder name is the id.
- An agent with no valid `description` is not visible to the model.
- `tools` is the list of tools of the run. With no `tools` key, the run gets
  each tool of the `ToolCatalog`, but not the operations that start agents.
  Only an explicit `Agent`, `Agent(a, b)`, or `agents` entry gives those
  operations. `Agent(a, b)` lets the run start only the agents `a` and `b`. A
  run with a caller and with no such entry gets an `agents` tool with only
  `send agent` and `send caller`. `disallowedTools` removes tools from the
  list, and `disallowedTools: Agent` removes the `agents` tool.
- `model` is a Router slot (`standard` or `flash`) or a model reference of the
  profile. With no `model` key, a run that an agent starts uses the slot of
  that agent, and a run that the host starts uses the default slot of the
  `AgentEnvironment`.
- `skills` puts the body of each named skill into the instructions of the run.
- `maxTurns` limits the passes through the tool loop. `compactionPrompt` is
  the fold prompt of the agent.
- `disable-model-invocation: true` removes the agent from the `agents` tool.
  `user-invocable: false` removes its slash command.
- `enabled: false` turns the agent off: it stays in the catalog and in
  `list agents`, but it cannot start, and it is not in the slash commands. A
  search with `enabled:true` does not give it. A value that is not `true` or `false`
  turns it off too. The nearest layer wins, thus a nearer `AGENT.md` with only
  `enabled: false` in its frontmatter turns off the agent of a farther layer.
- `tags` is a list of tags: `tags: [review, security]`. The entry of the agent
  in `agents.facts.yaml` of the user layer adds tags, also to an agent that
  only a read-only layer holds. `tag agent` and `untag agent` of the `agents`
  tool, and `addTags` and `removeTags` of `updateAgent`, change the tags.
- `$ARGUMENTS` in the body is the prompt of the run. The body can include
  partials with `{% include "house-rules.md" %}`. The search starts in
  `agents/<name>/_partials/`, then `agents/_partials/`, then `_partials/` of
  the layer root.

The layers are, from lowest to highest: the marketplace layers, then
`defaults < user < project`. When two layers hold the same agent folder, the
highest layer wins, and the registry records an advisory for each lower copy.
An agent that is not valid gives a diagnostic, and the good agents next to it
load. `list diagnostics` of the `agents` tool and the `diagnostics` query of
the `agents` endpoint give each diagnostic in pages of 10 with a cursor, with
the severity `ERROR` (the agent does not load), `WARNING`, or `ADVISORY`.

## Skills and agents

Skills and agents are separate things. A skill is text that a model reads in
its current context. An agent is a new context with its own system prompt. An
agent uses skills in two ways: the `skills:` key preloads the body of each
named skill into the instructions of the run, and the `skills` tool lets the
run find and use a skill. Both read the one skills registry of the
`AgentEnvironment`. To run a skill in its own context, prompt an agent that
has the `skills` tool to use the named skill.

## Usage

```swift
import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import FoundationModelsSkills
import Marketplace

// The host makes the dependencies: two dotfolder stacks and one marketplace store.
let agentStack = DotfolderStack(
    name: "agents",
    workingDirectory: projectDirectory,
    defaultsDirectory: shippedAgentsURL,
    userDirectory: userConfigURL)
let skillStack = DotfolderStack(
    name: "skills",
    workingDirectory: projectDirectory,
    defaultsDirectory: shippedSkillsURL,
    userDirectory: userConfigURL)
let market = MarketplaceStore(
    sources: [MarketplaceSource(marketplaceURL)],
    layout: SkillMarketplaceLayout.skills,
    cacheDirectory: cacheDirectory,
    policy: MarketplacePolicy(fetchTimeout: nil),   // the host sets a limit for a fetch, or none
    stream: .cancellableStream,
    stack: agentStack)   // the facts file of the marketplaces is in its user layer

// The registry init reads no file. Start the store, then load the catalog.
let registry = AgentRegistry(
    marketplaces: market, stack: agentStack, variables: ["project": "acme"], watchService: watchService)
await market.start()
try await registry.load()
let listing = registry.catalog().listing   // [AgentListing], one for each agent

// Skills are separate from agents. An agent uses skills through its
// `skills:` preload and through the `skills` tool. The environment makes the
// `skills` tool from this one registry, and adds it to its tool catalog.
// The mode `.open` lets a skill run its scripts. An app in the App Sandbox
// gives `.sandboxed`.
let skills = SkillsRegistry(marketplaces: market, stack: skillStack, mode: .open, watch: .none)
let environment = try await AgentEnvironment.make(
    profile: profile, skills: skills, workingDirectory: projectDirectory,
    inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
    personNoticeSink: DroppingPersonNoticeSink())
let runner = AgentRunner(registry: registry, environment: environment)

// Host-driven: start a run, then wait for its final text.
let run = try await runner.start("security-reviewer", prompt: "Review Sources/Parser.swift.")
let review = try await run.result()

// Model-driven: a root Router session gets the agents tool, and the same skills tool as the runs.
let agentsTool = try await AgentsTool.make(context: AgentsToolContext(runner: runner))
// A `start agent` call waits for the run up to `inlineSettleGrace` seconds. A run that
// ends in that time gives its final message as the output of the call. With 0, each
// run goes to the background at once. This host has no UI for questions, thus the
// session is headless: a question ends at once with a cancel and a reason.
let root = profile.standard.makeSession(
    configuration: SessionConfiguration(
        instructions: "You give work to agents with the agents tool.",
        workingDirectory: projectDirectory,
        tools: [agentsTool, environment.skillsTool],
        inlineSettleGrace: 0, correctiveRetryCap: nil,
        personNoticeSink: DroppingPersonNoticeSink(),
        userPresence: .headless))
let events = await root.streamSessionEvents()   // subscribe before the first message
let askID = try root.send("Ask code-reviewer to review Sources/Parser.swift.")
_ = try await root.awaitAnswer(of: askID)       // wait on an id only after send returned it

// The run works in the background. When it ends, the Router gives its
// final message to the root session as mail, and the root answers it.
// An answer to mail alone holds none of the ids that the host sent. A failed
// answer to mail alone also ends the wait: no reply comes for that mail.
let hostMailIDs: Set<MailID> = [askID]
var answer: String?
for await output in events {
    if case .answered(let mailAnswer) = output.event, !mailAnswer.mailIds.contains(where: hostMailIDs.contains) {
        answer = mailAnswer.reply
        break
    }
    if case .answerFailed(let failure) = output.event, !failure.mailIds.contains(where: hostMailIDs.contains) {
        break
    }
}

// The Router does not know the runs of a session: cancel them before close().
await runner.cancelRuns(caller: root.id)
await root.close()
```

`profile` is the `LanguageModelProfile` that the host Router resolves. The
runs and the root session use the same profile, thus the same models. The
registry, the skills registry, and the store are the same instances for the
host session and for each run.

The skills registry is the one source of the skills. `AgentEnvironment.make`
makes the `skills` tool from it, and adds the tool to its tool catalog under
the name `skills`. The `skills:` preload reads the same registry, with the
same visibility rule, thus an agent cannot preload a skill that its `skills`
tool hides. Give `environment.skillsTool` to the root session. Do not
register a `skills` tool in the `ToolCatalog` of the host: that is a
programmer error, and it stops the process. `AgentEnvironment.make` is
`async throws` because it builds the search index of the tool. Its
`skillsSelectionModel`, `skillsCatalogCharacterLimit`, and
`skillsVisibility` parameters go to `SkillsTool.make`. Each search
of the `agents` tool chooses with the same `skillsSelectionModel`. A host that
must put the `skills` tool in its own tool registry first makes the tool with
`AgentEnvironment.makeSkillsTool(skills:)` and gives it to `make` as
`skillsTool`, with the same visibility rule, selection model, and character
limit: then the environment uses that one tool.

The registry reads the files in `load()`, not in its init. Call `load()` after
`market.start()`, thus the catalog holds the agents of the marketplace. With
`watchService` (the one `DotfolderWatchService` of the host, over the one
`FolderWatcher` of the process), the registry builds the catalog again when a
file changes, and `registry.onReload` gives each new catalog.

A run that the host starts gives its final text to `result()`. A run that a
model starts with `start agent` gives one final message to the calling
session. The message names the agent and the run, then holds the full text:
"Agent `name` (`id`) finished.", a blank line, and the final text. Thus a
model that started two agents can tell which result came from which.

A `start agent` call waits for its run up to the settle period of the session,
`SessionConfiguration.inlineSettleGrace`. The host states it: it has no
default. `AgentEnvironment.defaultInlineSettleGrace` (6 seconds) is the value
for a host with no period of its own. A run that ends in that time gives its
final message as the output of the call, and no mail comes. A run that
continues gives the pending envelope of the Router, and works in the
background. When it ends, the Router records the final message, sends a
`runSettled` event, and gives the message to the session as mail. The session
answers the mail with no call of the host. `0` sends each run to the background
at once. The required `inlineSettleGrace:` of `AgentEnvironment.make(...)` sets
the settle period of the session of each run, thus of the runs that a run
starts. The required `correctiveRetryCap:` sets how many corrective answers in
a row an operation tool of each run gives, or `nil` for no cap, the same as for
the root session of the host.

`AgentRunner` is also a `SlashCommandProviding`: each agent that the user can
start is one slash command. The run of a command works in the folder of the
session that runs the command.

`AgentsTool` is also a `GraphQLEndpointTool` (FoundationModelsExtras). Its
`graphQLEndpoints` is one endpoint, `AgentsGraph`: the `agents` endpoint,
version `4`, with the scope of the session folder. It reads the same registry
as `list agents`, thus a reload shows in both. A host finds the endpoint in
the tools of a session, which it holds as `any Tool` values, with
`tool as? any GraphQLEndpointTool` and its `graphQLEndpoints`. A host with no
tool gets the same endpoint from its registry with `registry.agentsGraph()`.
The registry makes the endpoint one time, thus each `agents` tool over one
registry, of each session and each run, gives the same instance. A tool with
only the message operations gives it too: the endpoint reads the catalog of
the session folder, not the grant of one run. The model sends no GraphQL text
to the tool.

`AgentsTool` is also a `GraphQLCatalogGroupProviding` (FoundationModelsExtras).
Its `graphQLGroups` is one group, `agents`, for the one schema of a host. The
standard fields `list`, `show`, `search`, `diagnostics`, `cursor`, `add`,
`update`, `trash`, `restore` and `emptyTrash` delegate to the root fields of
the endpoint, and so do `check` (`agentRun`), `agentRuns`, `runCursor`,
`start`, `send` and `cancel`. The feeds are `agentsChanged` and
`agentsRunChanges` (`runChanges`). The endpoint keeps its own names.

A client follows the catalog with the root `cursor` and the subscription
`changes(after:)`: one `AgentChange` for each reload that adds, changes or
removes an agent, with the ids in `added`, `changed` and `removed`. The client
queries `cursor` first, then the agents in a second request, then it subscribes
with that cursor. The registry has one change log, thus each endpoint over it gives the same
cursor. A `reload()` returns after its change is in the log. A cursor of
another run of the host, a cursor that is too old, or a cursor after the
newest change gives `RESYNC_REQUIRED`, and the client reads the catalog again.

The query `agents` gives pages of 10 with a cursor (`first`, `after`), the
same pages as `list agents`, and takes the same `filter`. A cursor holds its
list: a cursor of a different `filter` gives `INVALID_CURSOR`.

The `agents` endpoint has no schedule fields. `schedules`, `schedule`,
`scheduleCursor`, `scheduleChanges`, `addSchedule`, `updateSchedule` and
`removeSchedule` moved to the `schedules` endpoint (below). A name that moved
to another endpoint is not an alias, thus the `agents` endpoint gives
`GRAPHQL_VALIDATION_FAILED`, the error of an unknown field, for each of them.

The Swift API of `AgentRunner` has no schedule method. Use
`ScheduleRunner`, `SchedulesTool` and `SchedulesGraph`.

The endpoint also does the work of the tool. `startAgent` starts a run and
never waits, `sendAgent` sends a message to a run, and `cancelAgent` cancels a
run, with the checks of `start agent`, `send agent` and `cancel agent`.
`agentRun(id:)` and `agentRuns` give the runs, as `check agent` does, and do
not change its memory. A model that calls through its GraphQL tool starts a
run with its session as the caller, and sees only its runs. A client of the
host, for example the app, starts a host-driven run, and sees each run. With no runner, a work
mutation gives `RUNNER_NOT_AVAILABLE`. `runChanges(after:)` gives one change for each run that
starts (`added`), changes its status or ends (`changed`), in the shared form of the changes, with
the same visibility; `runCursor` gives the cursor of the newest change, and a cursor that the log
cannot resume after gives `RESYNC_REQUIRED`. A UI then does not poll `agentRun`.

### The schedule operations

A schedule file, `<layer>/schedules/<id>/SCHEDULE.md`, has its own operations,
`SchedulesTool`. They are not a model tool: each operation is in GraphQL only,
thus a model reaches the schedules with the `graphql` tool, in the group
`schedules`. A host mounts the group, not a tool, and runs each operation of a
field with `perform(_:)`. A host makes the operations for each session, over
the one `ScheduleRunner` of its process, the display name of this Mac, and the
folder of the session:

```swift
let schedules = try SchedulesTool.make(
    runner: scheduleRunner, machineName: computerName, sessionFolder: sessionFolder)
```

Its operations are `list schedules`, `show schedule`, `search schedules`
(also `find`), `list diagnostics`, `add schedule`, `edit schedule`,
`trash schedule` (also `remove` and `cancel`), `restore schedule`,
`empty trash`, `enable schedule` (also `resume`), `disable schedule` (also
`pause`), `tag schedule`, `untag schedule`, and `start schedule` (also `run`).
Each schedule shows its state on this Mac (`ACTIVE`, `PAUSED`, `ENDED`,
`UNASSIGNED` or `OTHER_MACHINE`), and the Mac that fires it by its display name, never by its
id. `machine: "this"` is the one word for this Mac, and `add schedule` gives
this Mac by default. The id of a Mac of the query `machines` of the endpoint
moves a schedule to that Mac. A schedule file that did not load stays in
`list schedules` with its reason.

### The schedules endpoint

The GraphQL endpoint `schedules` gives the same schedules to the clients of
the host. A host makes one endpoint for its one `ScheduleRunner`, with the
display name of this Mac, and keeps it:

```swift
let schedulesGraph = try SchedulesGraph(runner: scheduleRunner, machineName: computerName)
```

Its scope is the server. Each schedule operation is a field with the same
parameters and aliases: the queries `schedules` (pages of 10, `filter`, and
`is:trashed` for the Trash), `schedule(id:)`, `searchSchedules` and
`diagnostics`, and the mutations `addSchedule`, `updateSchedule` (also
`enabled`, `addTags` and `removeTags`), `trashSchedule`, `restoreSchedule`,
`emptyTrash` and `startSchedule`, each with one `input`. A client follows the
changes with `cursor` (also `scheduleCursor`) and `changes(after:)` (also
`scheduleChanges`). `startSchedule` has the fact `delegate` in the field
marks.

The operations that the host makes with its endpoint give the group
`schedules` (`GraphQLCatalogGroupProviding`), with the same standard fields as
the group `agents`, `start` (`startSchedule`), and the feed `schedulesChanged`.
A host that composes its one schema before a session exists uses
`SchedulesGraph.schemaOnlyGroup()` and `AgentsGraph.schemaOnlyGroup()`, which
need no scheduler and no registry:

```swift
let schedules = try SchedulesTool.make(
    runner: scheduleRunner, machineName: computerName, sessionFolder: sessionFolder, graph: schedulesGraph)
```

### Messages to a run

A caller can send a message to a run that is still running. A model calls
`{"op": "send agent", "id": "<id>", "message": "<text>"}`, and the run answers
the message before it ends. A host calls
`try run.deliver("<text>", from: .user)` for a run that it started, and a
session uses `from: .session(id)`. The call gives `.delivered`, or
`.ended(state)` for a run that ended. Each other sender throws
`AgentRunMessageError.unsupportedSender`.

The run holds a message that comes before its task prompt is in the mail
queue, and mails it at once after the task prompt. The mail queue is first
in, first out, thus the session of the run gets each message after the task
prompt. A run that ended gets no
message, and the call gives a corrective: "The run `id` ended (`state`), and
it gets no more messages. Start a new run." A run with a caller sends a
message to that caller with `send caller`. The message comes to the caller as
mail, and the run continues to work. A run that has no caller gets a
corrective with the code `INVALID_AGENT`, whose correction starts "You have
no caller". Each message through the `agents` tool gives
one `agent.message.sent` log record and span event. The record never holds
the text of the message.

[`Tests/FoundationModelsAgentsTests/ReadmeExampleSource.swift`](Tests/FoundationModelsAgentsTests/ReadmeExampleSource.swift)
holds a copy of the example. `ReadmeExampleTests` compares the texts, and
runs the copy with a scripted profile over the fixture library. Thus the
example compiles and runs.

### Restore after a stop

A process can stop while runs work. The recording of each run stays on disk,
and the host can bring the runs back after a restart. A restored run is the
same session, not a new one. Its tools and instructions come from the current
agent files and the current tool catalog.

A run is one-shot: it ends one time. An ended run is never started again. A
restore makes a new `AgentRun` for the recorded session of a run that did not
end.

The host marks a session as ended with a closure that it gives to the
environment:

```text
let environment = baseEnvironment.withSessionEnding { session, reason in
    try await directory.markEnded(session, reason: reason)
}
```

A run calls the closure when it reaches a real end: it finished, it failed, or
a user cancelled it. The mark is durable before the result goes anywhere. If
the mark fails, the run logs the error and gives its result all the same, with the
reason after the result (a two-part error with the code `INTERNAL`). The run writes no
mark, thus its session stays unended on disk, and a child whose caller claimed its call
is marked ended at the next restore, not run again.
`runner.stop()` is for the shutdown of
the process. It marks nothing and posts no result, thus a later start of the
host can restore the runs. `runner.cancelRuns(caller:)` is for a session that a
user closes, and it marks the runs as cancelled.

After a restart, one call does the whole order for one caller session:

```text
// Before the host restores its own session, get the claims for the calls of its children:
let claims = await runner.claims(of: sessionID, directory: directory)
// Restore the session of the host with `claimingRuns: claims`, then:
let report = await runner.restoreInterrupted(of: sessionID, caller: nil, directory: directory)
// ... answer the resume request of the client ...
report.resumeAll()
```

`restoreInterrupted` reads the recorded children, selects those with no ended marker, reads
the status of their calls, restores each child with `deferStart` as a child of its caller run
(the children of each restored child too), and returns the runs not started. The report holds:

- `restored`: the runs, each run before its children.
- `failed`: each child that was not restored, with a short reason. A child whose ancestor was
  not restored is in the list with `isDescendantOfFailed`. The claim of a failed child on its
  live caller ends as lost, unless the error is transient (`isTransient`).
- `unreadable`: the sessions whose recorded children could not be read, with the reason. The
  call never throws, thus the resume of the host session goes on.
- `resumeAll()`: starts the runs, the children first and the callers last.

Pass `caller:` when `sessionID` is the session of an agent run of the runner. A child that the
runner holds already is skipped, thus a second call for the same caller restores nothing. The
task prompt of a child is `$ARGUMENTS` of its agent body. A run writes its task prompt to
`task-prompt.md` beside the `index.md` of its session when it makes the session, before the
host sees the run. Thus a kill after the host sees the run, also before its first answer,
restores it with its prompt. The restore reads that record under the recording root of the
environment (`withRecordingRoot(_:)`), and else the first prompt that the Router recorded. A
host that knows the prompt gives it in `prompts:` (session id to prompt), and that prompt wins.
A child with no prompt from these sources is not restored blind: it is in `failed` with the
reason "its task prompt was not recorded", and its claim ends as lost, so the model of the
caller sees the loss and can run the agent again.

The steps in detail:

The host does these steps for each caller session, from the root session down:

```text
let children = try await directory.recordedChildren(of: caller)
let toRestore = AgentRunRestore.select(children: children)   // no ended marker
let statuses = (try? await directory.runStatuses(of: caller)) ?? [:]
let claims = AgentRunRestore.claims(for: toRestore, statuses: statuses)
// Restore the caller with `claiming: claims` first. Then restore each child:
let run = try await runner.restore(child, prompt: "", deferStart: true)
// Start the runs when all of them are restored, the children first:
run.resume()
```

- A child is selected when it has no ended marker.
- A claimed call is an orphan call in the journal of the caller. The restored
  child completes the original `start agent` call with its result. A child whose
  call is not an orphan is restored too, and its result comes as mail.
- `deferStart: true` keeps a run from starting. A restored child joins the
  family of its caller when it is restored. Call `resume()` for the children
  first and for the caller last, thus the caller does not end before its
  children are attached.
- A restored run has no live `start agent` call of its caller. It sends its
  result to the caller as mail when it ends. A caller that is a run of the
  runner gets the mail directly. For a caller that is not a run, for example the
  root session of the host, give `callerMail` to the environment: a closure that
  sends a message to a caller session and returns the `MailID` of the mail that it posted, or `nil`.
  `AgentRun.deliver(_:from:)` also gives the `MailID` of the message in the session of the run:
  `.delivered(MailID)`, also for a message that the run holds until its task prompt is sent.
- `AgentRun.completionToken` is the token of the first `start agent` call, thus
  `check agent` and `cancel agent` find a restored run with the old token.
- The host calls `restore` after it answered the resume request of its own
  client. The call does no work before.

Rules that the host must know:

- `restore` needs the mark closure (`withSessionEnding`). Without it, `restore` throws
  `sessionEndingMissing`, because a restored run that cannot mark its end would be restored
  again at each start.
- Restore the caller before its children. Give the restored caller run as `caller:` to
  `restore` for a child that is a child of a run. The runner then takes the real depth from the
  chain, checks `maxDepth`, and adds the child to the family of the caller. A `caller:` that is
  not the caller session of the child throws `callerMismatch`.
- `restore` checks `maxDepth` for each restored run.
- The Router refuses a restore of a session whose Move to Trash runs now: `restore` throws
  `sessionInTrash`. The user discards that run, thus the claim of its call ends as lost. The
  Router also refuses a restore of a session that a different restore holds now: `restore`
  throws `sessionRestoreInProgress`. That restore owns the claim, thus the claim stays open.
  `restoreInterrupted` lists both children in `failed`, with the error as the reason. While a
  restore holds the id of a session, the Router refuses a tag, a Move to Trash, a Put Back and
  each other change of its record with `liveSession`, and the restore completes.
- When the claim of the original call is completed, the caller gets a short wake-up mail and the
  result is in the transcript as the result of the call. When there is no claim, the mail holds
  the result. For a caller that is not a run, give `withClaimCompletion` to the environment: a
  closure that completes the claim on the live session of the caller and returns `true` when it
  did.
- The mark is durable before the result goes out. If the mark fails, the run logs the error and
  gives its result all the same, so that the caller does not lose it. The `toolAnswer` of the
  reason (`AgentRunEndError`, code `INTERNAL`) comes after the result, after a blank line. The
  session stays unended on disk, thus the next restore finds the run. The restore marks a child
  ended, and does not run it again, when its call in the journal of its caller is completed. For
  a caller that is not live, give `withCallRecording` to the environment:
  `{ try await directory.recordCompletedCall($1, of: $0, outcome: $2, detail: $3) }`. The runner
  then records the completed call before the result goes as mail. When that record also fails,
  the person gets a notice through the person notice sink of the environment, because the work
  can run again at the next start. Treat a failing mark closure as an error of the host.
- A crash between the mark and the mail loses the result. This is at most once by design. The
  model sees that the call was interrupted, and it can run the agent again.
- The quit path of the host calls `runner.stop()`, never `cancelRuns(caller:)`. `stop()` marks
  nothing and posts no result. `cancelRuns(caller:)` is for a session that a user closes, and it
  marks the runs as cancelled. Suspend the sessions of the Router before `stop()` on a normal
  quit.

### State of the runs

A host that shows the runs reads them as values:

- `run.snapshot` is an `AgentRunSnapshot` of one run: `id`, `agentID`, `agentName`,
  `agentDescription`, `callerSession`, `parentRunID`, `depth`, `completionToken`,
  `workingDirectory`, `progress`, and `status`.
- `status` is `.working`, `.waitingForChildren`, `.paused(reason)`, `.finished`,
  `.failed(reason)`, or `.cancelled`. `status.isRunning` is `true` for the first three.
- `await runner.snapshots()` gives one snapshot for each run in operation and each retained
  record.
- `await runner.runChanges()` gives an `AsyncStream<AgentRunSnapshot>`. It starts with the
  current snapshot of each run in operation, so a late subscriber misses nothing. After that it
  gives one snapshot for each change of a status, not for each event of a session. It finishes
  at `runner.stop()`.

## Install

macOS 27 or later. The package is not on a registry. Add it to the
dependencies of your `Package.swift` as a git dependency on the `main` branch
of `git@github.com:swissarmyhammer/FoundationModelsAgents.git`, and add the
`FoundationModelsAgents` product to your target.

## Documentation

- The DocC catalog in
  [`Sources/FoundationModelsAgents/FoundationModelsAgents.docc`](Sources/FoundationModelsAgents/FoundationModelsAgents.docc)
  has articles on the catalog, the runs, the `agents` tool, the final
  message, and the group `schedules`.
- [`docs/skills-and-agents.md`](docs/skills-and-agents.md) tells what
  transfers from skills to agents, how one plugin gives skills and agents,
  and the partials rule.
- [`Examples/agent-library`](Examples/agent-library) is a fixture library with
  local layers, a marketplace, and broken files. The tests and the demo use it.
- [`Examples/agents-demo`](Examples/agents-demo) is the demo executable:
  `--chat`, `--fan-out`, `--watch`, and `--marketplace`.
