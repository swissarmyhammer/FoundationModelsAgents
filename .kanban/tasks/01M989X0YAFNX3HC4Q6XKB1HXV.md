---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m98qbzxv9t16bcw6mwba7rqw
  text: '2026-12-07, from the coordinator: Extras origin/main 9d67fef has the field marks and the one gate (additions with defaults; nothing breaks). API: `OperationFact` {read, change, delete, network, send, delegate}; `OperationDescriptor(…, facts:)`; `GraphQLFieldOperation(tool:descriptor:renamedParameters:)`; `GraphQLFieldMark(externalViewer:operation:)`; `GraphQLFieldMarks([coordinate: mark])`; `GraphQLEndpoint.fieldMarks` (default `.none`); `GraphQLEndpoint.nameRules` (an endpoint with its own name rules MUST give them, or the gate does not see its aliases). The host calls `GraphQLGate.check` before `execute`; this package only declares the marks and the facts: `run agent` and `start schedule` are `.delegate`; `remove agent` and `remove schedule` are `.delete`. Applies also to S5 (01M98MEJ0V) and S6 (01M98MEN9N).'
  timestamp: 2026-12-07T17:03:37.403028+00:00
- actor: claude-code
  id: 01m9cxdc8r74789nrav9dj18ax
  text: '2026-12-09: done by 01M9ASB00E (b4286be, pushed): the agents endpoint has startAgent, sendAgent, cancelAgent, agentRun and agentRuns; send caller is tool only (no field), by the coordinator''s decision. Closed.'
  timestamp: 2026-12-09T08:06:11.992837+00:00
position_column: done
position_ordinal: ffde80
title: The endpoint has a field for each verb of the agents tool that runs work
---
## What

Order of the user (2026-12-07, contract TestudoApp f06aadeb, rule 5): "All verbs, also work". Each operation of the tool has a query or a mutation with the same names, aliases and result. A verb that runs work is a mutation, so the endpoint refuses a viewer with the trust `external` (`EXTERNAL_CLIENT_READ_ONLY`).

## Audit (FoundationModelsAgents 9dc6508, verified against the code)

MISSING in the endpoint: `start agent` (`Tool/AgentsToolOperations.swift:158`), `check agent` (`:304`), `cancel agent` (`:338`), `send agent` (`:364`), `send caller` (`:456`), `start schedule` (`Tool/AgentsToolScheduleOperations.swift:319`).

DIFFERENT, for this card:
- `schedule agent` / `addSchedule`: `sessionId` is optional in the tool and required in the input (`Graph/AgentsGraphScheduleMutations.swift:15`).
- `list schedules` / `schedules(sessionId:)`: with no `sessionId`, the tool gives the schedules of the calling session, and the field gives those of each session.

The test `workIsNotInTheEndpoint` (`Tests/FoundationModelsAgentsTests/CatalogConformanceTests.swift:71`) pins that the endpoint has only six mutations. It changes.

## Design first

Send the coordinator the fields and what a run gives back through GraphQL (the run id at once, and the result by `check` or a subscription) before code. Open points: the caller of a run that a client starts (a client has no session id of a tool call), and how a client gets the result mail of the run.

## Acceptance Criteria

- [ ] The design is agreed with the coordinator.
- [ ] Each verb above has a mutation or a query with the names and aliases of the tool, and a test compares the two sides.
- [ ] An external viewer gets `EXTERNAL_CLIENT_READ_ONLY` for each new mutation.

#feature