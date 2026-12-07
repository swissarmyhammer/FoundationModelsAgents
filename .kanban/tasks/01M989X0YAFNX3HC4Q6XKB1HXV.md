---
assignees:
- claude-code
position_column: todo
position_ordinal: '8280'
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