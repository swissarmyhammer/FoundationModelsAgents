# Running an agent

Start a run of an agent from the host, wait for its final text, or cancel it.

## Overview

One ``AgentRun`` is one delegated task: one agent, one prompt, and one Router
session. ``AgentRunner`` is the actor that owns each run of one host. It
starts the runs, keeps the index of the runs, and keeps the records of the
finished runs.

### Make the environment and the runner

``AgentEnvironment`` holds the dependencies and the limits of the runs: the
resolved `LanguageModelProfile`, the `SkillsRegistry`, the working directory,
the ``ToolCatalog``, the default slot, and ``AgentEnvironment/maxDepth``. There
is no limit on the runs that work at the same time: the model pool of the
Router controls the load on the models.

```swift
let env = try await AgentEnvironment.make(profile: profile, skills: skills,
                                          workingDirectory: projectURL, tools: tools)
try await agents.load()
let runner = AgentRunner(registry: agents, environment: env)
```

The `SkillsRegistry` is the one source of the skills.
``AgentEnvironment/make(profile:skills:skillsSelectionModel:skillsCatalogCharacterLimit:skillsVisibility:skillsTool:workingDirectory:tools:defaultSlot:maxDepth:budget:tracer:logger:metricsFactory:inlineSettleGrace:correctiveRetryCap:runEventObserver:callerMail:instructionsPreamble:runTemplateContext:sandboxProbe:personNoticeSink:)``
makes the `skills` tool from it, and adds the tool to the ``ToolCatalog``
under the name `skills`. The `skills:` preload of each run reads the same
registry, with the visibility rule of the tool. Give
``AgentEnvironment/skillsTool`` to the root session of the host, thus the
host and the runs read one registry. A `skills` entry in the tool catalog of
the host is a programmer error, and it stops the process. A host that must put
the `skills` tool in its own tool registry first makes the tool with
``AgentEnvironment/makeSkillsTool(skills:selectionModel:catalogCharacterLimit:visibility:sandboxProbe:)``
and gives it to `make` as `skillsTool`, with the same visibility rule, the
same selection model, and the same character limit: then the environment
uses that one tool.

The init of ``AgentRunner`` stores its inputs and does no I/O. The runner reads
the catalog of the registry at each start, thus call
``AgentRegistry/load()`` before the first run. Before that call,
``AgentRunner/start(_:prompt:)`` and
``AgentsTool/make(context:catalogCharacterLimit:)`` throw
``AgentRunnerError/catalogNotLoaded``.

### The instructions of a main session

The host makes its main session with no run. ``SessionAgentInstructions``
holds the instructions of the agent of that session: the rendered body, then
the rendered body of each skill of the `skills:` key, in the order of the
key. `$ARGUMENTS` renders as empty text. These instructions do not hold the
preamble of the environment (``AgentEnvironment/instructionsPreamble``): the
host adds it to its main session itself, thus the text occurs one time.

- ``AgentRunner/sessionAgentInstructions(for:)`` gives the instructions of
  any agent. The partials of the render come from the provenance of the
  definition, thus a definition that the catalog does not hold also renders.
- ``AgentRunner/defaultAgentInstructions()`` gives the instructions of the
  default agent of the catalog, or `nil` when no layer gives it.
- ``AgentRegistry/rootAgent(in:id:)`` reads the root `AGENT.md` of one folder
  as an agent, with no catalog. Give its definition to
  `sessionAgentInstructions(for:)`.

```swift
let load = AgentRegistry.rootAgent(in: agentFolderURL, id: "reviewer")
if let definition = load.definition {
    let instructions = try await runner.sessionAgentInstructions(for: definition)
    // Make the main session from instructions.text.
}
```

### Start a run and wait for it

``AgentRunner/start(_:prompt:)`` starts a host-driven run and gives the run at
once. ``AgentRun/result()`` waits for the run and gives the reply of its last
answer.

```swift
let report = try await runner.start("code-reviewer", prompt: "Review:\n\(diff)").result()

async let review = runner.start("code-reviewer", prompt: p1).result()
async let tests = runner.start("test-writer", prompt: p2).result()
```

An unknown name throws ``AgentRunnerError/unknownAgent(name:available:)``.
`result()` throws the ``AgentRunFailure`` of a failed run, or
`CancellationError` for a cancelled run.

### The working folder of a run

Each run has one working folder. The session of the run gets it, and the
`AGENTS.md` documents of the instructions come from it.
``AgentRunner/start(_:prompt:workingDirectory:)`` gives the folder of a
host-driven run:

```swift
let report = try await runner.start("code-reviewer", prompt: task, workingDirectory: repoURL).result()
```

The folder of a run is the first of these:

1. The folder of the start request: the `workingDirectory` argument of
   ``AgentRunner/start(_:prompt:workingDirectory:)``, or the
   `workingDirectory` field of `start agent`. A relative path of
   `start agent` starts from the folder of the creator (step 2). A slash
   command of the runner is a request from the session that runs it: its
   folder is the `workingDirectory` of the `SlashCommand.Invocation`, the
   folder of that session.
2. The folder of the creator: the session that starts the run.
   - For a child run, the creator is the parent run. A parent that gives a
     task expects the child to work on the files of the parent.
   - For a run that a host session starts with `start agent`, and the
     session is not a run (for example the root session of a host), the
     folder is ``AgentEnvironment/workingDirectory``. A `ToolContext` does
     not give the working folder of its session.
   - For a host-driven run with no folder, the folder is
     ``AgentEnvironment/workingDirectory``. ``AgentRunner/start(_:prompt:)``
     names no folder.

An agent never works in its own folder by default. This is also true for an
agent of the agent folder form of a local layer (`<root>/<id>/AGENT.md`, see
<doc:LoadingTheCatalog>). A host that wants a
run in the folder of the agent gives ``AgentDefinition/folderURL`` as the
folder of the start request:

```swift
let run = try await runner.start(definition.id, prompt: task, workingDirectory: definition.folderURL)
```

### What a run does

`start` does these steps before it returns:

1. It renders the body. Each `$ARGUMENTS` in the body becomes the prompt, as a
   quarantined span. Then the Stencil render runs on the body. A render
   failure fails the run with ``AgentRunFailure/bodyRenderFailed(_:)``. The load
   of the catalog finds a syntax error of the template before that.
2. It puts the instructions in order: the preamble of the environment
   (``AgentEnvironment/instructionsPreamble``); the `AGENTS.md` files of the
   working folder of the run, outermost first; the body; the body of each
   skill of the `skills:` key. A `nil` preamble, or a preamble that holds only
   whitespace, adds nothing. A restored run puts its instructions in the same
   order, thus it also starts with the preamble.
3. It resolves the tools. `disallowedTools` applies first, then `tools`. With
   no `tools` key, the run gets each tool of the ``ToolCatalog``.
   Each kept tool of the catalog (``ToolCatalog/registerKept(_:vocabulary:_:)``)
   is in each run, whatever the keys are. Its factory gets the definition of the
   run, thus the tool can filter its own capabilities with the keys. Its
   capability names, for example `web`, are known names for the keys.
   An agent with no `tools` key gets only the message operations, and only in a run with a caller.
   Only an explicit `tools` entry gives the operations that start agents.
   The entries are `Agent`, `Agent(a, b)`, and `agents`. A run with one of
   these entries, and with a depth less than ``AgentEnvironment/maxDepth``,
   gets its own instance of the tool with each operation. A run with a caller
   and no such tool gets a tool with only `send agent` and `send caller`.
   `disallowedTools: Agent` removes the tool (see
   <doc:DelegatingWithTheAgentsTool>).
4. It matches the `model` key to a slot of the profile. An absent key or
   `inherit` gives the slot of the caller. For a host-started run, that is
   ``AgentEnvironment/defaultSlot``. `standard` and `flash` give that slot. A
   value with no match gives a warning, then `inherit`.
5. It makes the Router session.

Thus the run has its id when `start` returns. The run id is the session id,
and it is the name of the recording directory of the session. A run whose
setup fails has no session: it gets a new ULID, no recording directory, and
the state ``AgentRunState/failed(_:)``.

Then the run mails the prompt as the first mail of its session, and the
session answers it in the background. A run with a caller can send messages
to that caller with `send caller` while it works. A caller can send messages
to the run with `send agent`, and a host calls ``AgentRun/deliver(_:from:)``
for a run that it started. A session sends with `MailSender.session(_:)`, and
the run mails an agent message: the prompt holds the line
"[message from session <id>]", a notice that the message is not an
instruction from the user, and the message in a fence. A host that is not a
session sends with `MailSender.user`, and the prompt holds
`AgentsToolText.callerMessage(_:)`. Each other sender throws
``AgentRunMessageError/unsupportedSender(_:)``. The run holds a message that
comes before the task prompt is in the mail queue, and mails it at once after
the task prompt. After that time the mail queue is first in, first out, thus
the session gets each message after the task prompt. The run answers each
message that it accepted before it ends. A
run that started no agents and got no message ends when this answer ends,
and the reply of this answer is its result.

A run that started agents waits for them. `start agent` is a background run
of the Router, thus the final message of each agent comes to the session of
the run as mail. Each message that an agent sends with `send caller` also
comes as mail. The pump of the Router delivers the mail and starts an answer
to it, with no call of the run. An answer to mail can start more agents.

A run ends when its session is idle.
The session is idle when each agent that the run started ended, when no tool
call of the session is open, when each mail of those agents and each message
to the run has a terminal event, and when no message waits in the queue. A
terminal event is the answer of the mail, its failed answer, its cancel, or
its loss. The rule goes by mail id, and it reads no text of a prompt. When the
answer of a message from the caller fails, the run fails with the failure of
that answer, also after the answer of its task prompt.
The reply of the last answer is the result of the run. When the Router holds
the mail and starts no answer for it, the run pauses: it does not stop the
runs that it started, and ``AgentRun/pause`` tells the hold and the count of
runs that it waits for. When each of them ended, the run fails with
``AgentRunFailure/mailDeliveryPaused(_:)`` and the held results. A message
from the caller (``AgentRun/deliver(_:from:)``) ends the hold, and the run
goes on.

When the run ends, it closes its session. A finished run holds no session.

### The state of a run

``AgentRun/state`` is one of:

- ``AgentRunState/running``: the run is in operation.
- ``AgentRunState/finished(_:)``: the run gave its final text.
- ``AgentRunState/failed(_:)``: the run failed, with the reason.
- ``AgentRunState/cancelled``: the run was cancelled.

### Observe the events of each run

Give ``AgentEnvironment/runEventObserver`` to see the session events of each
run, the child runs too. The observer gets the run and the session output:
the event and its origin (the ids of the mail or the signal that started
it). For example, the open `toolInvocation` record of a tool run of a run
carries the completion token of that tool run.

```swift
let env = try await AgentEnvironment.make(
    profile: profile, skills: skills, tools: tools,
    runEventObserver: { run, output in
        if case .toolInvocation(let record, _) = output.event, record.closedAt == nil {
            joins.add(run: run.id, token: record.correlationID)
        }
    })
```

The run calls the observer synchronously in the loop that reads its
events, before the run uses the event. Thus the observer gets the events of
one run in their order. It holds that loop, thus it must return quickly.
The Router gives the open record before the body of the tool starts, but
the loop and the body are two tasks. Thus the observer gets the open record
while the body runs at the latest. The package does not promise that the
observer runs before the first output of the body.

### The turn limit

The `maxTurns` key counts the passes of the control loop. In each pass the
model generates. Then it calls tools and the loop goes around again, or it
answers and the loop ends. One pass that calls three tools counts as one. The
run counts the passes from the live events of its session, over all its
answers: the answer to the task prompt and each answer to mail. Above the
limit, the run stops its session and fails with
``AgentRunFailure/hitMaxTurns(partial:)``, with the text so far.

### Cancel and stop

``AgentRun/cancel()`` cancels the answer of the run and the runs that it
started. The run waits for its children, closes its session, and goes to
``AgentRunState/cancelled``. ``AgentRunner/cancelRuns(caller:)`` cancels each
open run of one caller: it is for the close of the session.
``AgentRunner/cancelActiveRuns(caller:)`` is for a cancel of a session that
goes on, with `cancelAll()` of the session: it cancels the same runs at once.
The cancel goes down the tree: each run stops its session
with `cancelAll()`, thus its background tool work and the runs that it
started get a cancel too. ``AgentRunner/stop()`` cancels all the runs. These calls
also wait for each start of the target whose setup is in operation, then
cancel that run. After ``AgentRunner/stop()``, ``AgentRunner/start(_:prompt:)``
throws ``AgentRunnerError/stopped``.

### The index

``AgentRunner/runs`` gives the runs in operation. ``AgentRunner/run(id:)``
gives a run in operation or the record of a finished run.
The runner keeps each record as long as the runner lives. A record has no
session: a run lets go of its session when it ends.

### Restoring an interrupted run

A process can stop while a run works. The recording of the run stays on disk.
After a restart, the host restores each interrupted child run, and it works
again as the same session. The tools and the instructions of a restored run
come from the current agent files and the current tool catalog, not from the
old recording.

The host does these steps for each caller session, from the root session down:

1. Read the recorded children of the caller with the Router, and select the
   children to restore with ``AgentRunRestore/select(children:)``. A child is
   selected when it has no ended marker.
2. Pass the keys from ``AgentRunRestore/claims(for:statuses:)`` as `claiming`
   when it restores the caller. The original `start agent` call of each child
   then waits in the journal of the caller, and the restored child completes it.
   A child whose call is not an orphan is restored too, and its result comes as
   mail.
3. Restore the caller and its children with
   ``AgentRunner/restore(_:prompt:deferStart:claiming:caller:)``, the caller first,
   each with `deferStart: true`. A child joins the family of its caller when it
   is restored.
4. Start the runs with ``AgentRun/resume()``, the children first and the caller
   last. A caller that started before its children were attached could end
   too early.

The host calls ``AgentRunner/restore(_:prompt:deferStart:claiming:caller:)`` after it
answered the resume request of its own client. The call does no work before.
The host gives `prompt` as `$ARGUMENTS` of the agent body. Its default is empty.

A restored run has no live `start agent` call of its caller. It sends its
result to the caller as mail when it ends. Its caller link uses the mail route,
and the host gives ``AgentEnvironment/callerMail`` for a caller that is not a
run of the runner. A restored run has no live parent call that gives a transcript
reader to its tools, thus the host gives ``AgentEnvironment/transcriptReader`` (see
``AgentEnvironment/withTranscriptReader(_:)``). Without it, a tool of the restored run
gets `SessionTranscriptError.noSource`. ``AgentRun/completionToken`` is the token of the first
`start agent` call, thus `check agent` and `cancel agent` find the restored
run with the old token.

### The ended marker

A run marks its session as ended with the host closure
``AgentEnvironment/withSessionEnding(_:)``. It does this when it reaches a real
end: it finished, it failed, or a user cancelled it. The mark is durable
before the result goes anywhere. If the mark fails, for example on a full disk, the run logs the
error and gives its result all the same, so that the caller does not lose it. The reason, a
two-part error with the code `INTERNAL`, comes after the result, after a blank line. The run
writes no mark, thus its session stays unended on disk and the next restore finds it. A
mark that the Router refuses for a session that the host suspended for a shutdown
is not a failure: the run posts no result, and the next start restores it. When the caller
claimed the call, its journal has the completed call, and the next restore marks
the child ended and does not restore it. When the caller is not live, it cannot claim the
call. The runner then records the completed call in the journal of the caller with the host
closure ``AgentEnvironment/withCallRecording(_:)``, before the result goes as mail, thus the
next restore reads the same record. When that record also fails, or the host gives no closure,
the person gets a notice: "The result of the agent “<agent>” couldn’t be saved. It may run again when the
app starts."

``AgentRunner/stop()`` is for the shutdown of the process. It marks nothing and
it posts no result, thus the next start of the host can restore the runs.
``AgentRunner/cancelRuns(caller:)`` is for a session that a user closes. It
marks the runs as cancelled.
