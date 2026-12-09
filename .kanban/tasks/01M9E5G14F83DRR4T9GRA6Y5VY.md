---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9e79dca03x1hjn9v7pvby0h
  text: 'Done in 13f12be (with Extras 190a058). Extras makes the refusal in GraphQLGate.check(..., refusesUnknownCaller: true), before any group resolver runs; a group resolver does not see the viewer, thus Agents needs no code in the groups. The Agents test sends the trash mutation of agents and schedules from four origins (person, root model, child run, unknown); only the unknown caller gets UNKNOWN_CALLER. The host (ACPAgent) turns the flag on for its one endpoint.'
  timestamp: 2026-12-09T20:18:02.250568+00:00
position_column: done
position_ordinal: ffe680
title: 'SECURITY: each mutation of agents and schedules refuses a call with no ToolContext and no viewer (UNKNOWN_CALLER)'
---
From the coordinator (2026-12-09), from ACPAgent's measured test: a mutation through the composed endpoint with NO ToolContext and NO viewer reaches the schedules `trash` resolver (NOT_FOUND only because the test id does not exist). The agents group refuses it only through the session scope (SESSION_REQUIRED), which is a side effect.

The user's rule: the gate fails closed for what it cannot resolve. Two layers: ACPAgent adds one host check with Extras' new shared code `UNKNOWN_CALLER`; this card is the Agents layer.

Work (starts when Extras sends the id of `UNKNOWN_CALLER`):
- Each mutation of the agents and schedules groups refuses a call that has no ToolContext and no viewer, with the code `UNKNOWN_CALLER`, before its resolver does any work.
- A test of the four origins for each group: a person (viewer), the root model (ToolContext of a root session), a child run (ToolContext of a run), and unknown (neither). Prove red first on the schedules trash path.

## Acceptance Criteria
- [ ] Each mutation of both groups refuses an unknown caller with UNKNOWN_CALLER, and the resolver does no work.
- [ ] A test covers the four origins for each group.

#security #bug