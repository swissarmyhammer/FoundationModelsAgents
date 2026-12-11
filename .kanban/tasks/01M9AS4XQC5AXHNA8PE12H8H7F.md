---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9gzk0p5r5xjh889f8c2r0hr
  text: |-
    ### finish — stuck
    - evidence: the umbrella card. Its only open part is step 5 (card 01M9ASB9A6RR), which waits for the coordinator's release.
    - next: close it with the step 5 card.
  timestamp: 2026-12-10T22:01:11.621543+00:00
position_column: todo
position_ordinal: '9980'
title: The tool surface of 2026-12-08
---
User decision 2026-12-08: TestudoApp features/catalog-contract.md (main 1e06c3fd), section "How a tool is offered to a model". HOLD: change no surface code until the coordinator releases each step (Extras/Multitool finish "The unified namespace" in Extras docs/SHARED-SURFACES.md).

## Marks of each operation (after S7: agents tool 18, schedules tool 14 = 32)
agents tool, BOTH (tool + GraphQL), 6: search agents (op `search`), start agent (`start`; `run`/`use` are the verb family), check agent (`check`), send agent (`send`), cancel agent (`cancel`), send caller (`send caller`).
agents tool, GRAPHQL ONLY, 12: list agents, show agent, list diagnostics, add agent, edit agent, enable agent, disable agent, tag agent, untag agent, trash agent, restore agent, empty trash.
schedules tool, GRAPHQL ONLY, 14 (schedules are GraphQL only): list schedules, show schedule, search schedules, list diagnostics, add schedule, edit schedule, enable schedule, disable schedule, tag schedule, untag schedule, start schedule, trash schedule, restore schedule, empty trash.
Total: 6 tool operations, 26 GraphQL only.

## Work it means here
- [ ] Each operation declares its exposure (GraphQL, tool or both; no default) with the Extras mechanism when it exists.
- [ ] The agents tool becomes the one `agents` noun tool with `op` in {search, start, check, send, cancel, send caller}; description and op choices generated from the declarations.
- [ ] The schedules tool is not mounted for a model any more; the schedules endpoint stays (and moves into the unified namespace group `schedules`).
- [ ] Rule 5: the 5 work verbs of agents (start, check, send, cancel, send caller) get GraphQL mutations/queries in the agents group; today the agents endpoint has none of them (only agents, agent, searchAgents, diagnostics, addAgent, updateAgent, trashAgent, restoreAgent, emptyTrash, changes).
- [ ] Both endpoints move into the unified namespace, grouped by catalog (`agents { … }`, `schedules { … }`), with the standard names inside each group; rename only when the coordinator says go, then new goldens.
- [ ] Tests and docs (docc DelegatingWithTheAgentsTool.md) follow; ACPAgent host mounts change with it.
#surface