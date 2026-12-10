# ``FoundationModelsAgents``

Load Claude-style sub-agents from a stack of folders and from marketplaces, and
run each agent in its own Router session.

## Overview

An agent is one folder in an `agents/` folder: `agents/<name>/AGENT.md`. The
YAML frontmatter of `AGENT.md` gives the name, the description, the tools, the
model, and the other keys. The body is the system prompt. The folder name is
the id of the agent: `agents/code-reviewer/AGENT.md` is `code-reviewer`. The
other files of the folder are the resources of the agent.

```markdown
---
name: code-reviewer
description: Reviews code for quality and best practices.
tools: Read, Grep
model: flash
---

You are a code reviewer. Analyze the code and give specific feedback.
```

An agent run is a new Router session in the same process. The run gets a task,
works in the background with its own context and its own tools, and gives back
one final text when it ends. While the run works, it and its caller can send
messages to each other. The caller keeps its own context.

The package has four parts:

- **``AgentDefinition``** decodes and validates one `AGENT.md` file.
- **``AgentRegistry``** keeps the catalog of the agent folders over the local
  layers and the marketplace layers.
- **``AgentRunner``**, **``AgentRun``**, and **``AgentsTool``** start the runs,
  drive each Router session, and give a model one tool, `agents`, with the
  operations to find an agent, to delegate a task, and to send messages
  between a run and its caller. The operations that add, edit, and remove an
  agent are in GraphQL only, in the group `agents`.
- **``ScheduleRunner``** and **``SchedulesTool``** keep the schedule files of
  the layers: one scheduler for each process fires the schedules of this Mac,
  and the group `schedules` and the ``SchedulesGraph`` endpoint list, add,
  edit and start them. The schedules are no model tool. The `agents` tool and endpoint have no schedule
  operation; an op on a schedule gets a corrective that names the group
  `schedules` of the `graphql` tool.

The host makes the dependencies: the `DotfolderStack`, the `MarketplaceStore`,
the `Router` and its resolved `LanguageModelProfile`, and the `SkillsRegistry`.
The host session and the sub-agents use the same instances.

### Skills and agents

Skills and agents are separate things. A skill is text that a model reads in
its current context. An agent is a new context with its own system prompt. An
agent uses skills through its `skills:` preload and through the `skills` tool.
The `skills:` key puts the body of each named skill into the instructions of
the run. ``AgentEnvironment`` makes the `skills` tool from the same
`SkillsRegistry`, and puts it in the ``ToolCatalog``. To run a skill
in its own context, prompt an agent that has the `skills` tool to use the named
skill.

## Topics

### Essentials

- <doc:LoadingTheCatalog>
- <doc:RunningAnAgent>
- <doc:DelegatingWithTheAgentsTool>
- <doc:TheFinalMessage>
- <doc:ManagingSchedulesWithTheSchedulesTool>

### The catalog

- ``AgentRegistry``
- ``AgentCatalog``
- ``AgentDefinition``
- ``AgentFrontmatter``
- ``AgentListing``
- ``AgentDiagnostic``
- ``AgentReloadReport``
- ``RootAgentLoad``
- ``SessionAgentRefusal``
- ``AgentWriteLayer``

### Schedules

- ``ScheduleCatalog``
- ``ScheduleDefinition``
- ``ScheduleDiagnostic``
- ``ScheduleRunner``
- ``ScheduleRecord``
- ``ScheduleState``
- ``ScheduleStateStore``
- ``ScheduleFiringStarter``
- ``ScheduleFiringStart``
- ``ScheduleFiringRun``
- ``ScheduleSessionStarter``
- ``ScheduleSessionHost``
- ``ScheduleSessionRequest``
- ``ScheduleFiringFolder``
- ``SchedulesTool``
- ``SchedulesToolContext``
- ``SchedulesGraph``

### Runs

- ``AgentEnvironment``
- ``ToolCatalog``
- ``AgentToolSelection``
- ``AgentsGrant``
- ``AgentRunner``
- ``SessionAgentInstructions``
- ``AgentRun``
- ``AgentRunState``
- ``AgentRunMessageOutcome``
- ``AgentRunFailure``
- ``AgentRunnerError``

### Delegation

- ``AgentsTool``
- ``AgentsToolContext``

### The GraphQL endpoint

- ``AgentsGraph``
- ``AgentsGraphError``
