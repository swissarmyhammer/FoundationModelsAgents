# Delegating with the agents tool

Give a model the `agents` tool, so that the model can find agents, start them,
ask about them, cancel them, write them, and send messages to them.

## Overview

``AgentsTool`` is one `OperationTool` with the name `agents`. These are its
operations on agents and on runs. The tool has no schedule operations: the
schedules are in the group `schedules` of the `graphql` tool (see "Schedules"
below).

| Operation | Parameters | Answer |
|---|---|---|
| `list agents` | `filter?`, `limit?`, `cursor?` | One page of the agents: one `- name: description` line for each agent, or for each match of the query `filter`, then the cursor of the next page. The list has the agents that the model can start, and the agents that are off, marked with ` (enabled: false)` after the name. The filter `is:trashed` lists the agents in the Trash. See "The pages of a list" and "The Trash" below. |
| `show agent` | `id` | The fields of one agent of the catalog. See "Show an agent" below. |
| `search agents` | `query`, `limit?`, `cursor?` | One page of the agents that match the query, best first, and the `nextCursor` of the next page. |
| `start agent` | `name`, `prompt`, `workingDirectory?` | In a Router session: the final message when the run ends in the settle period of the session, else the pending envelope of the Router. Outside one, at once: "Agent `name` started with the id `id`." |
| `check agent` | `id?` | At once: the state of the run. With no `id`, one block for each run of the caller. |
| `cancel agent` | `id` | What the cancel did. |
| `add agent` | `id`, `name?`, `description?`, `model?`, `color?`, `background?`, `enabled?`, `body?`, `content?`, `layer?` | The file that the add wrote and its layer, then the diagnostics of the agent. See "Writing agents" below. |
| `edit agent` | `id`, `name?`, `description?`, `model?`, `color?`, `background?`, `enabled?`, `body?`, `content?`, `path?`, `layer?` | The file that the edit wrote and its layer. After an edit of `AGENT.md`, also the diagnostics of the agent. |
| `trash agent` | `id`, `layer?` | Each folder in the Trash and its layer, the trash id, and the copy of a lower layer that applies now. See "The Trash" below. |
| `restore agent` | `id`, `trashID?`, `layer?` | The folder in its layer again, then the diagnostics of the agent. |
| `empty trash` | `ids?`, `layer?` | The count and each agent that the call deleted for good. |
| `enable agent` | `id` | The file that the call changed and its layer, then the diagnostics of the agent. When the agent is already on, a sentence that says so. |
| `disable agent` | `id` | The same for an agent that goes off. The agent stays in `list agents`, but it cannot start. |
| `list diagnostics` | `limit?`, `cursor?` | One page of the diagnostics of the catalog, one line for each, then the cursor of the next page. See "List the diagnostics" below. |
| `send agent` | `id`, `message` | At once: "The message was sent to Agent `name` (`id`)." The run answers the message before it ends. |
| `send caller` | `message` | At once: the message was sent to the session that started the run. The run continues. |

Each operation states its exposure (`@Operation(exposure:)` of
FoundationModelsExtras). A model sees only `search agents`, `start agent`,
`check agent`, `cancel agent`, `send agent` and `send caller`: the schema and
the description of the tool name only these. Each other operation of the
table is in GraphQL only, in the group `agents`, and a model call of it gets
the GraphQL-only text of Extras. `OperationTool.perform(_:)` of
``AgentsTool/operationTool`` runs each operation, also an operation in GraphQL
only. The payloads in this article are the payloads of that call.

The verb aliases are `stop` for `cancel`, `run` for `start`, `status` for
`check`, `all` for `list`, `find` for `search`, `get`, `read` and `fetch` for `show`, `create` and
`new` for `add`, `update` and `change` for `edit`, `remove`, `delete`, `rm`
and `del` for `trash`, and `untrash` and `putBack` for `restore`. The noun
alias is `parent` for `caller`.
`send parent` is the same call as `send caller`.

Each operation takes the singular and the plural of its noun: `list agent` is
the same call as `list agents`, and `remove agents` is the same call as
`trash agent`. `show` is different: `show agents` with no `id` is
`list agents`, and with an `id` it is `show agent`. With the plural a blank
`id` is no `id`. `show agent` with no `id` gives the first page of
`list agents`. A blank `id` of `show agent` is a given `id`, and it gives the
corrective of the missing `id`. `show` and `edit` alone are `show agent` and
`edit agent`. `show diagnostics` is `list diagnostics`. The `name` of `start agent` and the `id` of `show agent`,
`add agent`, `edit agent`, `trash agent`, `restore agent`, `enable agent` and
`disable agent` have the aliases `agent`, `agentName`, `agentId`, `agentID`, `agentType`,
`subagent` and `subagentType`.
The `id` of `show agent`, `trash agent`, `restore agent`, `enable agent` and
`disable agent` also has the alias `name`. The `ids` of `empty trash` has the
alias `id`. In `add agent` and `edit agent`, and in the inputs
of `addAgent` and `updateAgent`, `name` is the display name, not the `id`.
`layer` has the aliases `source` and `target`, `content` has `text`, and
`path` has `document` and `file`. The `agents` endpoint takes the same aliases
for `layer`, `content`, `path`, and the `id` of an agent.

The `id` of `check agent`, `cancel agent` and `send agent` is the id of a run.
There, `agent`, `agentId` and `agentID` are aliases of the `id`, and the name of
an agent in `agent`, with no `id`, gives the corrective of an unknown run.
`agentName`, `agentType`, `subagent` and `subagentType` name only an agent, and
are not aliases of that `id`. With an `id`, a name of an agent in one of them, or
in `name`, must be the agent of that run, or its name to show. Another agent gives
a corrective that names the two, and the call changes nothing.

The `workingDirectory` field of `start agent` names the working folder of the
new run. With no field, the new run works in the folder of its creator, the
session that makes the call: a child of a run works in the folder of its
parent, and a run that a host session starts, when that session is not a run,
works in ``AgentEnvironment/workingDirectory``. A relative path starts from
that same folder. The new run never works in the folder of its agent by
default. See "The working folder of a run" in <doc:RunningAnAgent>.

### Show an agent

`show agent` gives the fields of one agent, as the `agent(id:)` query of the
endpoint reads them:

```json
{"op": "show agent", "id": "reviewer"}
```

```text
id: reviewer
name: Code Reviewer
description: Reviews a change.
model: flash
color: blue
path: /path/agents/reviewer/AGENT.md
layer: project (root: /path)
enabled: true
diagnostics: none
body:
You are a code reviewer.
```

An agent with no `description`, `model` or `color` has no line for that field.
The `layer` is `defaults`, `user`, `project` or `marketplace`. The diagnostics
of the agent are lines of the form that `list diagnostics` gives. The body is
last, and it is as the file has it, not rendered.

The operation reads the catalog. Thus it also gives an agent that the tool
cannot start: an agent that is off, the default agent, and the agent of the
run. An id that no agent has gives a corrective with the code `NOT_FOUND`
whose correction is "No agent has the id `id`." with the ids of the catalog. A call that names two different agents,
for example in `id` and `name`, gives a corrective too.

### The pages of a list

`list agents` and `list diagnostics` give pages. A page has
10 items; `limit` gives another page size, 1 or more, with no largest size.
While more items follow, the answer has `nextCursor: <cursor>`, and a call with
that `cursor` gives the next page. Give the other parameters of the call
before again, for example the same `filter`. A page that does not fit the room
of one result gives fewer lines, and its cursor follows the last line that it
gives. A `limit` below one gives `INVALID_PAGE_SIZE`, and a text that is not a
cursor gives `INVALID_CURSOR`. The cursor of `list agents` is a cursor of the
`agents` query of the endpoint.

Each cursor holds the identity of its list: the name of the list and the
`filter`. A cursor of a different list or of a different `filter` gives
`INVALID_CURSOR` one time. Call again with no cursor to get the first page.

The cursor names the id of the last item of the page, because each list is
sorted by id. Thus an agent that is added or removed before the cursor moves
no other item: the next page gives no item two times and loses none.

The `filter` of `list agents` is a query of the syntax of the search. It tests
each item, and the list keeps its order. A filter that does not parse gives `INVALID_QUERY`, the one code of the metadata
registry for a query that does not parse (`SearchQuery.listPage`).

### Search the agents

`search agents` searches each agent that `list agents` shows, also an agent that
is off. It puts the best matches first, and it can give an agent that does not
have each word. The `filter` of `list agents` has the same syntax, but it is a
test: the list has only the agents that pass each term, in the order of the
catalog.

```json
{"op": "search agents", "query": "model:flash", "limit": 10}
```

`find` is the search verb of the catalog contract (decision D61 and the
contract of 2026-12-07), thus `find agents` is the same call as
`search agents`. A model finds an agent for a task with the task, or the kind of
work, as the query. `enabled:true` keeps only the agents that the model can
start now, and the guide of `query` says so:

```json
{"op": "find agents", "query": "enabled:true write unit tests for the parser"}
```

The search does the same steps as the `search skill` operation of the
`skills` tool, with the same parts of FoundationModelsSkills:

1. A `MetadataSearcher` ranks the descriptions and the bodies with keywords and
   with the cosine of the embedding. The embedding model is the `embedding` slot of the
   profile.
2. The selection model picks the best matches among the candidates. It is the
   `skillsSelectionModel` of
   ``AgentEnvironment/make(profile:skills:skillsSelectionModel:skillsCatalogCharacterLimit:skillsVisibility:skillsTool:workingDirectory:tools:defaultSlot:maxDepth:budget:tracer:logger:metricsFactory:inlineSettleGrace:correctiveRetryCap:runEventObserver:callerMail:instructionsPreamble:runTemplateContext:sandboxProbe:personNoticeSink:)``.
   With no selection model, the call gives the rank of step 1. When the answer
   of the selection model does not decode, the rank of step 1 answers the call,
   and the call does not fail.

The search never gives an agent that the model cannot see, the agent of the run
that holds the tool, or, for `Agent(a, b)`, an agent other than `a` and `b`.
The answer has one `- name: description` line for each match, best first, then
the `nextCursor` when more agents match, and the sentence that tells how to
start an agent. With no match, the answer is
"No agent matches this search. Do the task yourself."

FoundationModelsMetadataRegistry owns the search and the query syntax: see
`QUERY.md` of that package. This package gives it the metadata of each agent:

- Each key of the frontmatter with its value. `tools`, `disallowedTools` and
  `skills` are lists.
- `name`, the name to show, `layer`, and `enabled`.
- `tags`: the tags of the agent (see "The tags of an agent" below): the key
  `tags` of the file, the key `tags` in the map `metadata`, and the tags of the
  entry of the agent in the facts file. Thus `#tag` finds a tag of each of them.
- `created` and `updated`: the dates of the file when the frontmatter has none.
- The cross reference to the marketplace of the agent.

The search also reads the body of each agent. A snippet of the endpoint is the
sentence of the description or the body with the most words of the query.

A page has 10 agents, or `limit` agents. When the page does not fit the text
budget of the call (`ToolContext.modelTextBudget`), it has the agents that fit.
When more agents match, the answer has a `nextCursor`. Give it as the `cursor`
of the next call, with the same query. The metadata registry owns the cursor of
a search. A key of the query that no agent has matches nothing, and an answer
with no match names the key.

`text` and `q` are aliases of `query`, `first` is an alias of `limit`, and
`after` is an alias of `cursor`.

The endpoint has the same search as `searchAgents(query:first:after:filter:)`, over
each agent that `agents` gives. `first` is optional, with the default 10,
`limit` is an alias of it, and `cursor` is an alias of `after`. The optional
`filter` keeps only the matches that pass each of its terms, and does not
change the order. `search agents` of the tool has no `filter` yet. The page has `items`, each with the `item`
and its `snippets`, the `nextCursor`, the `unknownKeys` of the query, and the
`total` of the matches of the page and of each page after it. An
item has no score. The endpoint uses the search of a runner of the registry, thus
the tool and the endpoint rank in the same way. A registry with no runner has no
model, and its search ranks with keywords only.

The tool and the endpoint give the same codes for a wrong search. In the tool,
the answer starts with the code. `INVALID_QUERY` is a query that does not parse,
and the message has the place of the error. `INVALID_CURSOR` is a cursor that is
not valid or that belongs to another query. `INVALID_PAGE_SIZE` is a `limit` or
a `first` below one.

``AgentRunner`` holds one index for the tools of the host session and of each
run. A search waits for each reload that is in progress, and for the keywords of
the new catalog. Thus it finds each agent that a reload adds, also in a tool that
was made before the reload. It does not wait for the embedding of that agent.

### Messages between a run and its caller

A caller can send a message to a run that it started while the run works.
The `id` is the id of the run, or the completion token of the `start agent`
call:

```json
{"op": "send agent", "id": "<id>", "message": "Also check the error paths."}
```

The run holds a message that comes before its task prompt is in the mail
queue, and mails it at once after the task prompt. Thus the session of the
run gets the message after the task prompt. The run answers
each message that it accepted before it ends, and its final message still
comes to the caller as mail. A run that ended gets no message: the call gives
a corrective whose correction is "The run `id` ended (`state`), and it gets no
more messages. Start a new run." An id of a run of a different caller gives the corrective of
an unknown id. The id of the caller session is not the id of a run of the
caller, thus it gives the corrective of an unknown id too: a run sends to its
caller with `send caller` only.

A run with a caller can send a message to that caller while it works. Each
message wakes the caller, thus the caller sentence of the tool description
tells the model to send one only for a critical error that it cannot recover
from. The final message of the run comes to the caller on its own:

```json
{"op": "send caller", "message": "Blocked: the test database does not start (OperationalError: could not connect to server). I cannot go on."}
```

The message comes to the session of the caller as mail
(`SessionEvent.runMessage(_:)`), and the pump of the Router starts an answer
to it. The run continues to work. A run that started agents answers each
message of a child before it ends. The answers to messages count toward
`mailOnlyAnswerLimit` in the same way as the answers to final messages. When
the Router holds that mail and starts no answer for it, the run pauses: it
waits until each run that it started ended, then it fails with
``AgentRunFailure/mailDeliveryPaused(_:)`` and the held results (see
<doc:TheFinalMessage>). A message from its caller ends the hold. A session that has no caller, for
example a host session or a host-started run, gets a corrective with the code
`INVALID_AGENT`, whose correction starts "You have no caller".

A `send agent` call to a run of the caller, and a `send caller` call with a
message, write one `agent.message.sent` log record and span event. The record
holds the direction (`to_run` or `to_caller`), the outcome (`delivered`,
`ended`, or `no_caller`), and the length of the message. It never holds the
text of the message.

A message that goes out as mail also gives the host a typed record. The call attaches it to
its tool-call report with the schema name `FoundationModelsAgents.AgentMessageSent`, and the
host reads it from `SessionEvent.toolCallReport`. The model never sees it, and it holds no
text of the message. The JSON document has these keys:

| Key | Type | Meaning |
|-----|------|---------|
| `mailId` | string | The ULID of the mail in the session of the receiver. |
| `direction` | string | `toChild` for `send agent`, `toCaller` for `send caller`. |
| `receiverRunId` | string, only for `toChild` | The id of the run that got the message. |
| `receiverSessionId` | string | The ULID of the session that got the mail. |

A `send caller` call over the `start agent` call route (a caller that is a host session) posts a
`message` event and makes no mail, so it attaches no record.

### The mount of each operation

`start agent` is a background run.
Its `@Operation` declares `ToolMount(mode: .background)`, thus in a Router
session the call waits for the run up to the settle period of the session. A
run that ends in that time gives its final message as the answer of the call.
A run that continues gives the pending envelope, and works behind it. The
tool states no settle period of its own: the host sets it with
`SessionConfiguration.inlineSettleGrace`, and for the sessions of the runs
with `AgentEnvironment.make(inlineSettleGrace:)`.
The `next` sentence of the envelope names the run by its completion token.
The mail of the final message names the run by the same token. Then the
sentence tells the model that the envelope is not the result, and not to call
a tool to wait or to check. The model does other work that does not need the
result, or else it does nothing. The tool description does not tell the model
to call `check agent` for a run in the background.
The final message comes to the calling session as mail. The session injects
it as a new message, and that message starts the model again (see
<doc:TheFinalMessage>). `list agents`, `show agent`, `search agents`, `check agent`,
`cancel agent`, `add agent`, `edit agent`, `trash agent`, `restore agent`,
`empty trash`, `enable agent`, `disable agent`, `list diagnostics`,
`send agent`, and `send caller` are synchronous: each
call gives its real answer in the same answer of the model.

### The work of a run in the calling session

A run is one more background tool call of the calling session. The
`start agent` call holds one `WorkKind.childSession` lease in the
`WorkRegistry` of the calling session, with the id of the session of the
run. The lease opens before the run gets its task prompt. It ends when the
session of the run has no work (its `workEnded` event), and a new lease opens
when that session gets new work again. While the run waits only for the user,
the lease is suspended, thus the calling session has no work, and the answer
resumes the lease. The lease ends when the run ends: its session closed,
failed, or was cancelled, also by a cancel or a close of the calling session.
The work of the run, for example a lease of one of its tools, stays in the
registry of the session of the run.

### Make the tool

```swift
let agentsTool = try await AgentsTool.make(context: AgentsToolContext(runner: runner))
let root = profile.standard.makeSession(
    configuration: SessionConfiguration(instructions: "…", workingDirectory: projectURL,
                                        tools: [agentsTool] + otherTools, userPresence: .headless))
```

A host with no UI for questions makes its root session headless: a question
of the session then ends at once with a cancel and a reason.

The session of a run takes the user presence of the session whose
`start agent` call started it. The run sends each question of its session to
that session, one level up (`SubagentQuestionRelay` of the Router). Thus the
root session of the host gets the question of a run at any depth as
`SessionEvent.elicitationRequested(_:)`, with the same id and with the names
of the agents in `agentPath`. The host answers it on the root session with
`respond(elicitationId:response:)`, and the answer goes down to the run that
asked. A cancel of the run, `cancelAll()`, or `close()` of a session on the
way ends the question one time at each level. Under a headless root session,
each run session is headless too, thus its question ends at once with a
cancel. A host-started run is headless.

``AgentsTool/make(context:catalogCharacterLimit:)`` reads the catalog of the
runner one time. The model-visible agents go into two places:

- The description holds fixed sentences on delegation, then the agents. The
  fixed sentences tell the model to give an agent a whole unit of work: work
  that needs many reads, a long output, or a loop of fixes and tests. The
  model does a task of one step itself. It gives the work to the agent whose
  description matches it. When the list does not show all the agents or their
  descriptions, or no listed agent matches, the model calls
  `search agents`. When no agent matches after that, the model does
  the work itself. The model puts the full task in the `prompt`, because the
  agent sees only that prompt, and tells an agent that changes files to
  commit after each step that works, so that each commit is a point to undo
  to. Each call in the text
  names the tool `agents`, and the text tells that the value of `op` is not
  the name of a tool. The guidance of the group `agents`
  (`GraphQLCatalogGroup.toolGuidance(operations:)` of Extras) follows the
  fixed sentences: it tells that the agents are managed through GraphQL.
  With no `catalogCharacterLimit`, the agent
  list is the full list. With a limit, it uses the first form that fits: full `- name: description` lines, the
  same lines with the long descriptions cut to the longest length that fits
  and marked with `…`, names only, or as many names as fit and the count of
  the other agents with the `search agents` call. The fixed sentences are
  never cut.
- The `name` field of the schema is a plain string. `start agent` checks the
  name against the live catalog when the call runs.

Make a new tool for each session. The description stays as it was made, thus
the tool definition is the same for the whole session. After a reload, a
changed agent runs with the new definition, an added agent is in
`list agents` and `start agent` starts it, and a removed agent gives a
corrective answer with the current names.

The tool is `CatalogNoticing` (FoundationModelsExtras). Each session that
mounts it through `ToolMounting.makeWrapped`, a child session too, joins its
`catalogNoticeBoard`. A reload that adds or removes an agent that the tool can
start, or changes its description, posts one `CatalogChangeNotice` of the
`agents` kind to each of those sessions, for example
"Agents changed. New: `coder`: Writes and tests code." A reload that changes
only a body, or only an agent that the tool cannot start, posts nothing. Each
tool compares its own agents, thus a tool with `Agent(a, b)` announces only
`a` and `b`. A reload before a session mounts the tool reaches no session.

A host that closes the session of a tool calls
``AgentsTool/stopFollowing()``. The call stops the tasks that follow the
reloads for the tool and for the agent search of its runner, and returns when
they ended. Then a release of the tool and of the runner releases the whole
graph of the session. The call also returns when its caller is cancelled.

The tool is also `AgentLaunching` (FoundationModelsExtras). A host that casts
a tool of a session to it reads ``AgentsTool/launchableAgents()``: the agents
that the tool can start now, in catalog order, as `CatalogEntry` values with
the description on one line. The list reads the current catalog, thus it
follows reloads, and it applies the same limits as `start agent`: the allowed
names, and not the agent of the run. A tool with only the message operations
gives an empty list, and so does an empty catalog. The Router uses the list to
name an agent in its hint to delegate.

``AgentsToolContext/init(runner:allowedNames:)`` with `allowedNames` limits
the tool to those agents. The `Agent(a, b)` entry of a `tools` key gives the
same limit to the tool of a run.

The tool of a run does not offer the agent of that run. Its description,
and `list agents` do not hold that agent. A `start agent`
call with its name gives the corrective "You cannot start the agent `name`,
because it is your own agent. Do this task yourself." with the names that the
tool can start. A `send agent` call with the id of the run gives the corrective
"The id `id` is the id of your own run. You cannot send a message to your own
run." Thus a model of a run cannot give its own task to a new run of its own
agent. The tool of a host session is not a run, and it offers each agent.

### List the diagnostics

`list diagnostics` gives each diagnostic of the catalog, also of a file that
gave no agent, in pages. A page has 10 diagnostics; `limit` gives another
page size, 1 or more, with no largest size. While more diagnostics follow,
the answer ends with `nextCursor: <cursor>`, and a call with that `cursor`
gives the next page. A page that does not fit the room of one result gives
fewer lines, and its cursor follows the last line that it gives. A `limit`
below one gives `INVALID_PAGE_SIZE`, and a text that is not a cursor gives
`INVALID_CURSOR`. The cursor is also a cursor of the `diagnostics` query of
the endpoint. Each line has the severity, the code, the message, the id of the
agent, and the file:

```text
- ERROR NO_FRONTMATTER: <message> (agent `reviewer`, file `/path/reviewer/AGENT.md`)
```

The severity is `ERROR` (the agent does not load or does not start), `WARNING`, or `ADVISORY`.
The line of a folder whose name is not a valid id gives only the file. A
catalog with no diagnostic gives "The catalog has no diagnostics."

The codes of the diagnostics (``AgentDiagnostic/Code``):

- The load of a file: `INVALID_ID`, `NO_FRONTMATTER`, `DECODE_FAILURE`,
  `OLD_FORMAT`, `NOT_LOCAL`, `FAILED_READ`, `FAILED_RENDER`,
  `DISABLED_AGENT` and `INVALID_ENABLED`. `FAILED_RENDER` is a syntax error in the
  template of the body. The agent stays in the catalog, and it does not start. The
  load only parses the template, thus an error in a partial or in a value shows
  when the agent starts.
- The layers: `HIDDEN_COPY` and `DUPLICATE_DEFAULT`.
- The frontmatter: `MISSING_NAME`, `MISMATCHED_NAME`, `MISSING_DESCRIPTION`,
  `LONG_DESCRIPTION`, `EMPTY_MODEL`, `INVALID_ACCESS_KEY`, `UNSUPPORTED_KEY`,
  `UNKNOWN_KEY`, `IGNORED_BACKGROUND`, `WRONG_TYPE` and `DECODE_NOTE`.
- The tags and the facts file: `INVALID_TAGS`, `IGNORED_FACTS_ENABLED`,
  `FACTS_ORPHAN` and `FACTS_INVALID`. Each is the shared code of Extras
  (`CatalogTags.Code`); see "The tags of an agent" below.
- The environment of a runner: `UNMATCHED_MODEL`, `UNKNOWN_TOOL`,
  `AGENT_ENTRY_AT_MAX_DEPTH`, `UNKNOWN_SKILL` and `HIDDEN_SKILL`.

### The GraphQL endpoint

The tool is also `GraphQLEndpointTool` (FoundationModelsExtras). Its
`graphQLEndpoints` is one endpoint, ``AgentsGraph``: the `agents` endpoint,
version `4`, with the scope `sessionFolder`. The endpoint gives the
`agents`, `agent(id:)`, and `diagnostics` queries over the catalog of the
registry of the runner, the same catalog that `list agents` reads. Thus a
reload shows in the endpoint and in `list agents`. A host finds the endpoint
in the tools of a session, which it holds as `any Tool` values:

```swift
let endpoints = sessionTools.compactMap { $0 as? any GraphQLEndpointTool }.flatMap(\.graphQLEndpoints)
```

A host with no `agents` tool, for example before a session starts, gets the
same endpoint from its registry:

```swift
let endpoint = try registry.agentsGraph()
```

The registry makes the endpoint one time (EXTRAS-9 rule 1). Each `agents`
tool over one registry, of each session and each run, gives the same
instance. The endpoint reads the catalog of the registry, and it does not
keep the registry. A tool with only the message operations gives the
endpoint too: the endpoint reads the catalog of the session folder, not the
grant of the model, and a host lists the endpoint of the session folder, not
of one run.

The tool is also `GraphQLCatalogGroupProviding` (FoundationModelsExtras). Its
`graphQLGroups` is one group, `agents` (``AgentsGraph/catalogGroup``), for the
one schema of a host. Each field of the group delegates to a root field of the
endpoint: the standard fields `list`, `show`, `search`, `diagnostics`,
`cursor`, `add`, `update`, `trash`, `restore` and `emptyTrash`, and the fields
of the runs, `check` (`agentRun`), `agentRuns`, `runCursor`, `start`, `send`
and `cancel`. The feeds are `agentsChanged` and `agentsRunChanges`
(`runChanges`). `send caller` has no field. The endpoint keeps
its own names.

The `agents` query gives one `AgentPage` with `items` and `nextCursor`:
`agents(first: Int = 10, after: String, filter: String)`, sorted by id.
`limit` is an alias of `first`, and `cursor` is an alias of `after`. The page
and the filter are those of `list agents` (see "The pages of a list").

The `diagnostics` query gives one `DiagnosticPage` with `items` and
`nextCursor`: `diagnostics(first: Int = 10, after: String)`. `limit` is an
alias of `first`, and `cursor` is an alias of `after`. The `diagnostics` field
of an agent gives each diagnostic of the agent, with no page. Both give the
shared `Diagnostic` type of FoundationModelsExtras: `code`, `severity`, `id`,
`path`, and `message`. The `id` is the id of the agent, or null, and `agent`
is an alias of it. The `severity` is `ERROR`, `WARNING`, or `ADVISORY`, the
same names as in the answer of `list diagnostics`.

An agent of a marketplace has `marketplaceId`, the id of that marketplace, and
`marketplace { id sha }`, which also gives the commit of the snapshot. The two
fields are null for an agent of a local layer.

The root `cursor` query and the `changes(after:)` subscription give the
changes of the catalog (EXTRAS-9 rule 9). Each reload that adds, changes, or
removes an agent gives one `AgentChange` with the ids in `added`, `changed`,
and `removed`; a reload that changes nothing gives none.

A client that follows the catalog does these steps in this order:

1. Query `cursor`.
2. Query the state, for example `agents`, in a second request.
3. Subscribe to `changes(after:)` with the cursor of step 1.

Do not query the state before the cursor, or the two in one request: a change
that comes between them can be lost. With the correct order, a change can come
that the state already has. Thus the client queries `agent(id:)` again for each
added or changed id. After `RESYNC_REQUIRED`, it does the three steps again.

The registry has one change
log, thus each endpoint over the registry gives the same cursor, and a
`reload()` returns after its change is in the log. A cursor of another run of
the host, a cursor that is too old for the log, or a cursor after the newest
change gives `RESYNC_REQUIRED`.

`addAgent`, `updateAgent`, `trashAgent`, `restoreAgent` and `emptyTrash`
change the agent files (see "Writing agents" and "The Trash" below).

The endpoint also does the work of `start agent`, `send agent`,
`cancel agent` and `check agent`, with the same checks as the tool:

- `startAgent(input: StartAgentInput!)` starts a run, and never waits for it.
  The input has the fields of `start agent`: `name`, `prompt` and
  `workingDirectory`. A run whose setup failed is a run with the state
  `FAILED`, not an error.
- `sendAgent(input: SendAgentInput!)` sends `message` to the run `id`.
- `cancelAgent(input: CancelAgentInput!)` cancels the run `id` and the runs
  that it started.
- `agentRun(id:)` gives one `AgentRun`, or null for a run that the caller
  cannot see. `agentRuns(first:after:)` gives one `AgentRunPage` of the runs
  that the caller can see, oldest first. The two reads never wait, and they
  do not change the memory of `check agent`: the next `check agent` of the
  tool does not tell "nothing changed" because of a read of the endpoint.
- `runChanges(after:)` gives one change for each run that starts (its id in
  `added`), changes its status or ends (its id in `changed`), in the shared
  form of the changes, with the visibility of `agentRuns`: a model sees the
  runs of its session, a client of the host each run. `runCursor` gives the
  cursor of the newest change of the runs. A cursor that the log cannot
  resume after gives `RESYNC_REQUIRED`. A UI then does not poll `agentRun`.

An `AgentRun` has `id`, `agentId`, `agent`, `caller`, `parentRunId`, `depth`,
`state` (`RUNNING`, `FINISHED`, `FAILED` or `CANCELLED`), `startedAt`,
`result`, `failure`, `progress`, `workingDirectory` and `report`, the text
of `check agent`.

The caller of a call decides the run and the visibility. A model that calls
through its GraphQL tool has a `ToolContext`: its run has its session as the
caller, as in the tool, and it sees only the runs of its session. A client
of the host, or the host with no viewer, starts a host-driven run with no
caller, and nothing is mailed; it sees each run of each ``AgentRunner``. The
first runner of the registry starts each run, and a lookup reads each runner. `send caller` has
no field, because only a run has a caller.

A document is strict: the endpoint has one name for each field, and it
rewrites no name. The aliases of the tool are not names of the endpoint. A
wrong field, argument or `input` field fails validation with
`GRAPHQL_VALIDATION_FAILED`. The `message` is for a person, and
`extensions.correction` is for a model: it names the wrong name, the real
names near to it, and the real names of its place. For a name that the
endpoint took before, the correction gives the real name:

| Wrong name | Real name |
|---|---|
| `listAgents`, `allAgents` | `agents` |
| `findAgents` | `searchAgents` |
| `getAgent` | `agent` |
| `listDiagnostics` | `diagnostics` |
| `createAgent` | `addAgent` |
| `editAgent` | `updateAgent` |
| `removeAgent`, `deleteAgent` | `trashAgent` |
| `runAgent` | `startAgent` |
| `stopAgent` | `cancelAgent` |
| `name` and `agent` of `agent(id:)`, `agent` of `agentRun(id:)` and of a `Diagnostic` | `id` |
| `since` of `changes` | `after` |
| `text`, `source` and `target` of `AddAgentInput` and `UpdateAgentInput` | `content`, `layer` |
| `document` and `file` of `UpdateAgentInput` | `path` |

The errors of the agents:

| Code | Cause |
|---|---|
| `CATALOG_NOT_LOADED` | The host did not load the registry yet. |
| `NOT_FOUND` | No layer holds the agent of `updateAgent` or `trashAgent`, or the Trash holds no copy for `restoreAgent` or `emptyTrash`. |
| `AGENT_EXISTS` | The layer already holds the agent of `addAgent`, or of the copy of `restoreAgent`. |
| `AGENT_READ_ONLY` | Only a read-only layer holds the agent, or the input names a read-only layer. |
| `INVALID_AGENT` | The input or the new file is not valid. |
| `INVALID_QUERY` | The query of `searchAgents` does not parse. The message has the place of the error. The `filter` of `agents` does not parse. |
| `INVALID_CURSOR` | The cursor of `searchAgents` is not valid, or it belongs to another query. The cursor of `agents` is not valid, or it belongs to another list or filter. |
| `RUNNER_NOT_AVAILABLE` | No ``AgentRunner`` over the registry can do the work of `startAgent`, `sendAgent` or `cancelAgent`: the host made no runner, or it stopped the runner. |

For the run fields, `NOT_FOUND` names an unknown agent or a run that the
caller cannot see, and `INVALID_AGENT` names a blank prompt or message, an
agent that is off or not permitted, the depth limit, a folder that does not
exist, a run that ended, or the run of the caller itself. Each of these
errors gives the correction of the `agents` tool in `extensions.correction`,
for example the names of the agents that the caller can start, or the ids of
its runs.

The endpoint has no schedule fields: the schedules are in the `schedules`
endpoint (``SchedulesGraph``). `schedules`, `schedule`, `scheduleCursor`,
`scheduleChanges`, `addSchedule`, `updateSchedule` and `removeSchedule` moved
there. Each of these names gives `GRAPHQL_VALIDATION_FAILED`, the error of an unknown
field. Send the call to the `schedules` endpoint (see "Schedules" below).

The model sends no GraphQL text to the tool. The name, the description, and
the schema of the tool do not change.

### Answers are plain text

Each answer is plain text. A mistake of the model gives a corrective answer in
the same turn, never a thrown error. A corrective of an error is the shared
render of Extras, `{"code", "message", "correction"}` (the two-part error of
Extras `docs/SHARED-SURFACES.md`): `message` is the text for a person, with no
operation, tool or field name, and `correction` tells the model what was wrong
and what it can do now. The endpoint gives the same error with its correction
in `extensions.correction`. The correctives:

- An unknown or removed name, with the names that the model can start.
- A name outside `Agent(a, b)`.
- A blank prompt.
- A search with a blank query, a query that does not parse, a `limit` below one,
  or a cursor of a different query.
- A start that makes a run deeper than ``AgentEnvironment/maxDepth``. A
  host-started run has depth one, and a child has the depth of its parent
  plus one. The default is 3 (decision D72 of the host app, which the user
  confirmed on 2026-12-07): a root session, its subagents, and their
  subagents.
- An unknown id, or the id of a run of a different caller, with the ids of
  this caller.

### Agents that start agents

Only an explicit `tools` entry gives the operations that start agents.
The entries are `Agent`, `Agent(a, b)`, and `agents`.
An agent with no `tools` key gets only the message operations, and only in a run with a caller.
It gets the other tools of the ``ToolCatalog``, thus it cannot start agents.
Each run gets its own instance of the tool. This table gives the operations
of the tool of a run:

| The run | The operations of its `agents` tool |
|---|---|
| An `Agent` entry, and a depth less than ``AgentEnvironment/maxDepth`` | Each operation |
| An `Agent` entry at the depth limit, and a caller | `send agent` and `send caller` |
| No `Agent` entry, and a caller | `send agent` and `send caller` |
| Each other case, for example a host-started run with no `Agent` entry | No `agents` tool |

Each operation includes `add agent`, `edit agent`, `trash agent`,
`restore agent`, `empty trash`, `enable agent`, and `disable agent`. Thus a
run with an `Agent` entry under the depth limit can write agents too. No gate
stands in front of a write (D87).

A run has a caller when a `start agent` call started it. A host-started run
has no caller. `disallowedTools: Agent` removes the tool in each case. The
tool with only the message operations does not read the catalog, and its
description names no agent. The description of the tool of a run with a
caller ends with the id of the caller session and the `send caller` call.
When each run of an agent is at the depth limit, `runner.catalog()` gives a
warning for its `Agent` entry: a run with a caller gets only the message
operations, and a host-started run gets no `agents` tool.

A run that starts agents finishes only after each of them ends. There is no
limit on the runs that work at the same time. The final message of each child
comes to the session of the parent as mail, and the pump of the Router starts
an answer of the parent to it. The parent can start more agents in that
answer. The parent ends when its session is idle: no child is open, each
final message and each message of a child has a terminal event (usually its
answer), and no message waits. The reply of its last answer is its result. A cancel, or a
failure of the parent, cancels its children first.

### Skills through an agent

An agent uses skills through its `skills:` preload and through the `skills`
tool that ``AgentEnvironment`` puts in the ``ToolCatalog``.
To run a skill in its own context, start an agent that has the `skills` tool,
and tell it in the prompt to use the named skill.

### Not a code-mode surface

``AgentsTool`` does not conform to `ForkableTool`. A run is a session with
its own answers, and the final message needs a Router session as the caller.
Register the tool directly on a session.

### The operation of a call

``AgentsTool`` conforms to `OperationDescribing`. Thus the shared
`OperationLookup` of FoundationModelsExtras finds it, and
gives the operation of a call as the tool resolves it: the short model form,
each verb synonym, and the verb families (`start` = `run` = `use`; `read` =
`fetch` = `open`) give the declared name. `start`, `run agent`, `use agent`
and `run` each give `start agent`. A rule gate and the delegation hint of the
Router read this operation, not the raw `op` text. A call that the tool
refuses gives no operation: an unknown op, an op on a schedule in the
`agents` tool, and a call that names two agents. The tool resolves a call
through its model view, as Extras' `OperationTool.operationDescriptor(for:)`
does, thus an operation in GraphQL only gives no operation. ``SchedulesTool``
is not a model tool, thus a lookup does not find it.

### Slash commands

``AgentRunner`` conforms to `SlashCommandProviding`. It gives one command for
each user-invocable agent. A command starts a host-driven run with the text
after the name as the prompt, waits for it, and gives the final text. The run
works in the folder of the session that runs the command: the
`workingDirectory` of the `SlashCommand.Invocation`. See "The working folder
of a run" in <doc:RunningAnAgent>.

## Writing agents

The tool also makes, changes, and trashes agents (AG-9, D87, D175). These
operations are in GraphQL only: a model does not call them in the tool. The
writes go to `AgentWriter` over the local layers of the registry of the
runner. After each write that the writer does, the registry reloads. Thus a
`start agent` call in the same session starts the new agent, and the next
`list agents` call shows the change.

| Operation | Fields | What it does |
|---|---|---|
| `add agent` | `id`, `name?`, `description?`, `model?`, `color?`, `background?`, `enabled?`, `body?`, `content?`, `layer?` | Writes a new agent: `<layer root>/<id>/AGENT.md`, from the separate fields, or with `content` as its full text. |
| `edit agent` | `id`, `name?`, `description?`, `model?`, `color?`, `background?`, `enabled?`, `body?`, `content?`, `path?`, `layer?` | Changes the given fields of the `AGENT.md`, or replaces the full text of one file of the agent with `content`. |
| `trash agent` | `id`, `layer?` | Moves the agent folders of the agent in the layer to the Trash of the layer. |
| `restore agent` | `id`, `trashID?`, `layer?` | Puts a copy from the Trash back in its layer. |
| `empty trash` | `ids?`, `layer?` | Deletes copies in the Trash for good. |
| `enable agent` | `id` | Turns the agent on: writes `enabled: true` into its `AGENT.md`. |
| `disable agent` | `id` | Turns the agent off: writes `enabled: false` into its `AGENT.md`. |
| `tag agent` | `id`, `tags` | Adds tags to the agent (see "Tag and untag an agent" below). |
| `untag agent` | `id`, `tags` | Removes tags from the agent. |

```json
{"op": "add agent", "id": "reviewer", "description": "Reviews code.", "body": "You review code."}
{"op": "edit agent", "id": "reviewer", "color": "green"}
{"op": "add agent", "id": "tester", "content": "---\nname: tester\ndescription: Writes tests.\n---\n\nYou write tests."}
{"op": "edit agent", "id": "reviewer", "path": "checklist.md", "content": "- Check the error paths."}
{"op": "trash agent", "id": "reviewer", "layer": "project"}
{"op": "restore agent", "id": "reviewer"}
{"op": "empty trash", "ids": ["reviewer"]}
{"op": "disable agent", "id": "reviewer"}
```

The fields:

- `id` is the id of the agent: the name of its folder. The other names of the
  `name` field of `start agent`, for example `agent`, are aliases. `name` is an
  alias only where it is not the display name: in `trash agent`,
  `restore agent`, `enable agent` and `disable agent`. A call that gives two different ids
  changes no file.
- `name`, `description`, `model`, `color`, `background` and `body` are the
  separate fields of the `AGENT.md`. `name` is the display name. With no
  `name`, `add agent` writes the id. Only the agent `default` can have a different display name.
  `add agent` with no `content` must have a `description`. `edit agent`
  changes only the lines of the fields that the call gives, with the one
  line edit of Extras (`FrontmatterLineEdit`) that the schedule writes use
  too: each other byte of the file stays, with each comment. A text is
  written plain when YAML reads the plain form back as the same text, and
  else in double quotes. The edit never writes the frontmatter again from
  its parsed form. Thus a frontmatter in the flow form, such as `{a: 1}`,
  and a frontmatter that the reader reads only after its colon retry, are
  refused with a corrective that tells what to correct, and no file
  changes. An edit of a file with no frontmatter adds it: the fences and
  the keys of the call go before the text, and the text stays as the
  body. `enable agent` and `disable agent` use the same edit, thus they
  add the fences and the `enabled` key to a file with no frontmatter.
- `enabled` is also a separate field of `add agent`. `false` makes an agent
  that is off. With no `enabled`, the new agent is on. `enable agent` and
  `disable agent` change the state of an agent that exists.
- `content` is the full text of the file. For `AGENT.md`, it is the whole
  file with its frontmatter.
- `path` is the path of the file that the `content` of `edit agent` replaces,
  relative to the agent folder. With no `path`, the edit writes `AGENT.md`. A different path
  writes a resource of the agent, and the edit makes the folders of the
  path. The edit refuses an empty path, an absolute path, a path with a `..`
  component, and a path that goes out of the agent folder, also through a
  symbolic link.
- `layer` is `user` or `project`, in lower case or upper case. `everywhere` is
  the same as `user`. A different value gives a corrective that names the two
  layers and changes no file.

A call gives `content` or the separate fields, not the two. `path` goes only
with `content`. A call that does not obey these rules, or an add with no
`content` and no `description`, changes no file, and its corrective starts with
`INVALID_AGENT`. An edit with no `content` and no separate field changes no
file, and the answer says so.

The `addAgent` and `updateAgent` mutations of the endpoint take the same
fields. `updateAgent` takes `enabled` too, as `addAgent` does, and only
`updateAgent` takes `path`. They give the error `INVALID_AGENT` for the same
calls. A write that gives the `AGENT.md` a new warning or error is refused, in the
tool and in the endpoint, with `content` and with the separate fields. Nothing is
written. The answer of the tool starts with `INVALID_AGENT` and gives each
finding, thus the model can correct the text and send it again. A finding that
the file had before does not stop a write. A file with no frontmatter has the
findings of an empty frontmatter, for example no `name` and no `description`,
thus these findings do not stop a write that adds the frontmatter.

With no `layer`, `add agent` writes the user layer. `edit agent` and
`trash agent` write the writable layer of the highest precedence that holds
the agent. Thus they change the project copy of an agent that the project
layer holds, also when the user layer holds a copy too. They change the user
copy when only the user layer holds the agent. When only a read-only layer
holds the agent, the corrective tells the model to add an override. The
`addAgent`, `updateAgent` and `trashAgent` mutations of the endpoint use the
same rule, and give `AGENT_READ_ONLY` for a read-only layer.

``AgentWriteLayer`` gives the two layers. The target of a write is the
highest local layer of the registry with the source of the layer:

| `layer` | The target layer | The file of a new agent |
|---|---|---|
| `user` | The highest `.user` layer, for example the root settings folder of the host | `<user layer root>/<id>/AGENT.md` |
| `project` | The highest `.project` layer | `<project layer root>/<id>/AGENT.md` |

In ACPAgent, for example, the project layer is
`<working folder of the session>/.agents/`. When the registry has no local
layer of that source, the call gives the corrective "The '<layer>' layer is
not available here. Use a different layer." A `.defaults` layer and a
marketplace layer are read-only. A write never goes to them.

The rules of a write:

- The id must be valid: 1 to 64 characters of `a`-`z`, `0`-`9`, and `-`. It
  does not start or end with `-`, and it does not contain `--`.
- The ids `agents`, `partials`, `profiles`, `rules`, `schedules`, and
  `skills` are reserved. They are names of folders of the layer layout or of settings
  folders, and a write of such a folder damages other items of the layer.
  Each operation refuses them, and the corrective names the reserved ids.
- `add agent` refuses an agent that exists in the target layer, in either
  form. The corrective tells the model to use `edit agent`. A copy of the
  same id in a lower layer is not an error: the new agent overrides it.
- `edit agent` and `trash agent` refuse an agent that does not exist in the
  target layer. The corrective names each local layer where the agent exists,
  thus the model can select the correct layer, or add an override.
- When the layer holds both forms of the agent, `<root>/<id>/` and
  `<root>/agents/<id>/`, `edit agent` writes the form that the catalog reads:
  `<root>/<id>/`.
- `trash agent` moves both forms of the agent in its layer to the Trash:
  `<root>/<id>/` and `<root>/agents/<id>/`. Thus no copy of that layer stays
  in the catalog. A copy in a different layer stays, and it can win the id
  after the reload.
- A refused write changes no file. Each refusal is a corrective answer that
  tells the model what to do next.

Each write of a full text and each delete is a coordinated access
(`NSFileCoordinator`), thus a sync service sees the change. A change of the
separate fields or of the tags goes through the shared write of Extras (see
"Tag and untag an agent" below).

### The Trash

A decision of the user (2026-12-07): `trash agent` deletes nothing. It moves
each folder of the agent in its layer to the Trash of that layer by one rename,
byte for byte: `<layer root>/.trash/agents/<trash id>/<the path of the folder>`
(`LayerTrash` of FoundationModelsExtras). The trash id is a ULID: it gives the
time of the trash, and it keeps two trashes of one id apart. No walk of the
catalog reads the Trash. In a project layer, git sees the rename; add
`.trash/` to `.gitignore` to keep the Trash out of git.

- `trash agent` (aliases `remove`, `delete`, `rm`, `del`) answers with the
  trash id, and names the copy of a lower layer that applies now. An agent
  that only a read-only layer holds cannot go to the Trash: the corrective
  is "reviewer is read-only, so it cannot go to the Trash. To hide it, use
  disable agent." Its fact is `change`.
- `restore agent` (aliases `untrash`, `putBack`) puts the newest copy of the
  id back, from the Trash of any writable layer. `trashID` selects one copy,
  in any case, and `layer` one layer. Only a live agent with the id in the
  layer of the copy refuses the restore, and nothing changes. Its fact is
  `change`.
- `empty trash` deletes copies for good. It is the only operation that deletes
  an agent, and its fact is `delete`. The id of an agent selects each copy of
  it, and a trash id one copy. With no `ids`, it deletes each copy, also a
  folder of the Trash that is not readable. A call with no `op` never runs it.
- `list agents` with the filter `is:trashed` is the one way to see the Trash.
  A line of a copy names its layer and its trash id. The list is newest first:
  the trash id descending. A plain list and a search never show the Trash.
  The search index holds only the live agents, and `search agents` with a
  query that names `trashed` gives the error `INVALID_QUERY` whose message is
  "Search doesn’t include the Trash." and whose correction is
  `Trash.searchCorrective(group:)` of Extras: "The Trash is a list: use
  list(filter: "is:trashed") in the group `agents`, through the `graphql`
  tool."

The endpoint has the same parts: `trashAgent(input: TrashAgentInput!)`
(aliases `removeAgent`, `deleteAgent`) and `restoreAgent(input:
RestoreAgentInput!)` give the `Agent`; `emptyTrash(input: EmptyTrashAgentsInput!)`,
whose fields are each optional (`input: {}` empties the whole Trash), gives
`EmptyTrashPayload` with `count` and `ids`. The `Agent` has `trashID`,
`trashedAt` (ISO 8601, UTC) and `uncovered`, the live agent of a lower layer
that a trash uncovered; each is null for a live agent.
`agents(filter: "is:trashed")` lists the Trash.

### Enable and disable an agent

`enable agent` and `disable agent` write the `enabled` key of the `AGENT.md` of
the agent as a boolean. Each other key and the body stay. The two operations
take no `layer`: they write the writable layer of the highest precedence that
holds the agent. When only a read-only layer holds the agent, the corrective
tells the model to add an override.

An agent with no `enabled` key is on. When the agent already has the state, the
call writes no file and gives no change event, and the answer says "The agent
`reviewer` is already on. No file changed." A value of the key that is not
`true` or `false` also turns an agent off. Each of the two operations then
writes the key, thus the file is correct after the call. An `AGENT.md` with no
frontmatter does not load. Each of the two operations adds the fences and the
`enabled` key to it, as `edit agent` adds the fences and its keys, and the text
of the file stays as the body.

`edit agent` with `enabled` writes the same key with the same rules, thus
`edit agent` and `updateAgent` take the same fields. `enabled` with `content`
gives `INVALID_AGENT`: the full text holds the key.

In the endpoint, `enabled` of `Agent` gives the state, and `enabled` in the
input of `updateAgent` changes it with the same rules.

### Tag and untag an agent

`tag agent` adds tags to an agent, and `untag agent` removes tags from it. The
verb `label` is an alias of `tag`, `unlabel` is an alias of `untag`, and `tag`
is an alias of the field `tags`. The aliases come from the table of the
catalog contract of Extras. The `addTags` and `removeTags` fields of the input
of `updateAgent` do the same work in the endpoint, and `tags` of `Agent` gives
the tags (see "The tags of an agent" above).

```json
{"op": "tag agent", "id": "reviewer", "tags": ["security"]}
{"op": "unlabel agent", "id": "reviewer", "tag": ["security"]}
```

Each write of an agent of the user layer or the project layer is ONE call of
the shared write of Extras, `CatalogTags.write`: `tag agent`, `untag agent`,
`edit agent` with separate fields, `enable agent`, `disable agent`, and
`updateAgent` with no `content`. An added tag goes to the top-level key `tags`
of the `AGENT.md`, and the same tag leaves the facts entry of the agent. A
removed tag goes from the `AGENT.md` and from the facts entry. The write
changes the frontmatter in one line edit, and the findings rule of the
writes checks the new text before any write.

An agent that only a read-only layer holds, a `.defaults` layer or a
marketplace, takes no write to its `AGENT.md`. Its tags go to the facts file
`agents.facts.yaml` of the user layer.

These calls are refused, and no file changes:

- An empty tag, or a tag in both `addTags` and `removeTags`: `INVALID_TAGS`.
- `untag agent` of a tag that the read-only file of the agent has, also when
  the facts entry has the same tag: `INVALID_AGENT`, "The tag <t> is in the
  read-only file of <id>; it cannot be removed. Copy the item to a writable
  layer to change its file."
- `untag agent` of a tag that only `metadata.tags` has: `INVALID_AGENT`, "Move
  the tags of <file> to the top-level key tags." The line edit cannot change a
  nested key.
- `updateAgent` with `content` and a tag change: `INVALID_AGENT`, "The new
  content holds the key tags; give the tags there, or change them in a call of
  their own."
- A frontmatter that the line edit cannot change, for example a flow mapping:
  `UNEDITABLE_FILE`, in the tool and in the endpoint, for a tag change and for
  each other change of the fields.

A write that fails gives `FILE_FAILED`. When the write of the `AGENT.md`
fails after the write of the facts file, the shared write puts the facts entry
back. The answer of the tool starts with the code of each refusal, as the
endpoint gives it. A tag change that changes no tag writes no file, and the
answer says so.

The shared write writes a file in one atomic write of its own. It is not a
coordinated access (`NSFileCoordinator`), as the other writes of the writer
are.

### The default agent

The agent `default` is the root `AGENT.md` of the layer, and its folder is
the layer root. `add agent` with the id `default` writes
`<layer root>/AGENT.md`, and `edit agent` changes it. `trash agent` refuses
it: the corrective tells the model to use `edit agent`. A document of the
agent `default` cannot go into the folder of a different item: the folder of
an agent, `agents/`, `skills/`, `profiles/`, `_skills/`, `_rules/`, or `_partials/`.

### The answer and the change event

The answer starts with what the write did, for example
"Added the agent `reviewer` to the user layer: `/path/reviewer/AGENT.md`."
After a write of `AGENT.md`, the answer gives the diagnostics of the new
catalog for the agent, each with its severity (`ERROR`, `WARNING`, or
`ADVISORY`), its code, and its message. When the catalog does not hold the
agent after the reload, the answer says so first, with the diagnostics, thus
the model can correct the file with `edit agent`.

The reload gives one change event in the `changes(after:)` subscription of
the `agents` endpoint (see "The GraphQL endpoint" above): `add agent` puts
the id in `added`, `trash agent` puts it in `removed`, `restore agent` puts it
in `added`, and an edit of the
winning `AGENT.md`, an enable or a disable puts it in `changed`. A write that does not change the
catalog content of the id gives no change event:

- An edit of a file that is not `AGENT.md`.
- An edit with the same text.
- An edit of a copy that a copy in a higher layer hides.

The answer compares the catalog before the write with the catalog after the
reload, with the same rule as the change log. Thus the answer says "The
catalog did not change." exactly when the reload gives no change event for
the id. When a copy in a different layer wins the id, the answer also names
that layer, for example "The catalog did not change: the copy in the project
layer wins."

### The tags of an agent

An agent has tags, in the one form of each catalog noun
(`docs/SHARED-SURFACES.md` of FoundationModelsExtras, section "Tags").
`CatalogTags` and `CatalogItemFacts` of Extras read, merge and write them;
this package has no tag rule of its own.

- The top-level key `tags` of the `AGENT.md` holds the tags of the file, as a
  list: `tags: [review, security]`. One text, `tags: review`, is one tag, and
  it gives the advisory `INVALID_TAGS` that names the file. Each other value
  keeps only its text items, with the same advisory. An old `metadata.tags`
  counts too, with the advisory `INVALID_TAGS` that says to move the tags to
  the top-level key.
- The facts file `agents.facts.yaml` in the root of the highest user layer
  holds a `tags` list for an agent id. It keeps the tags of an agent that only
  a read-only layer holds, a `.defaults` layer or a marketplace, because that
  file takes no write. The facts follow the id, not the file.
- The tags of an agent are the tags of its file, then the tags of its facts
  entry, each tag once. Two tags are the same tag when their `TagKey` is the
  same, for example `Code-Review` and `code review`; the first spelling stays.
  `tags` of `Agent` in the endpoint gives them, and the search reads them.
- An entry of the facts file whose id is no agent gives the advisory
  `FACTS_ORPHAN`, and the entry stays. A facts file that does not parse gives
  the warning `FACTS_INVALID`, and no agent has its facts. An `enabled` in the
  entry of an agent of the user or the project layer gives the advisory
  `IGNORED_FACTS_ENABLED`: the `AGENT.md` holds `enabled`.
- A change of the facts file is a change of the catalog: the watch of the user
  layer sees it, and the reload gives `changed` for each id whose entry
  changed.

## Schedules

The schedules are not in the `agents` tool. The operations of
``SchedulesTool``, in the group `schedules` of the `graphql` tool, and the
`schedules` endpoint (``SchedulesGraph``) list, show, search, add, edit,
enable, disable, tag, start and trash the schedule files of the layers, and
``ScheduleRunner`` fires them. The schedules are no model tool. See
<doc:ManagingSchedulesWithTheSchedulesTool>.

The old schedule operations of the `agents` tool are gone: `schedule agent`,
`list schedules`, `show schedule`, `edit schedule`, `pause schedule`,
`resume schedule`, `start schedule` and `cancel schedule`. An op with the noun
`schedule` or `schedules`, and `schedule agent`, runs no operation. It gets
the error `UNKNOWN_OPERATION` whose message is "Schedules aren’t managed with
agents." Each schedule operation is in GraphQL only, thus the correction is
the GraphQL-only text of Extras for the schedule operation that does the work:

> The operation `add schedule` is in GraphQL only, in the group `schedules`. Use the `graphql` tool.

| Op of the `agents` tool | Operation of the group `schedules` |
|---|---|
| `schedule agent`, `add schedule` | `add schedule` |
| `list schedules` | `list schedules` |
| `show schedule` | `show schedule` |
| `edit schedule` | `edit schedule` |
| `cancel schedule`, `remove schedule` | `trash schedule` |
| `pause schedule` | `disable schedule` |
| `resume schedule` | `enable schedule` |
| `start schedule`, `run schedule` | `start schedule` |

An op on a schedule that no schedule operation does, for example
`check schedule`, gets the correction with no operation: "The agents tool has
no schedule operations."

The Swift API of the runner has no schedule method. Use ``ScheduleRunner``,
``SchedulesTool`` and ``SchedulesGraph``.
