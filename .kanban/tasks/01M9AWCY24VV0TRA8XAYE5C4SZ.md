---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9awe5ew8m4p3h4jnfd1s4vt
  text: '2026-12-08, coordinator correction: do NOT start step A before Extras says by name that its A0 is on main. Extras'' catalog conformance still requires each mutation to refuse an external client, and GraphQLFieldMark(externalViewer:) and GraphQLViewer(trust:) are required. The removal stays OUT of the S7 push. The work-verbs lane keeps the external checks until then.'
  timestamp: 2026-12-08T13:10:40.348219+00:00
position_column: done
position_ordinal: ffcd80
title: Remove the external client concept (step A)
---
User decision 2026-12-08: the "external client" concept goes. There is one kind of connection, and a valid token has full access. STEP A, now, breaks none: remove each check of `.external` trust, `requireMutationAccess`/`requireLoadedCatalog`, the code EXTERNAL_CLIENT_READ_ONLY, and each test and golden description of it in Graph/ (AgentsGraph, AgentsGraphError, AgentsGraphMutations, AgentsGraphSchema+Mutations, AgentsGraphTrash), ScheduleGraph/ (SchedulesGraphMutations, SchedulesGraphSchema+Mutations), docc DelegatingWithTheAgentsTool.md, Tests/Fixtures/agents.graphql and schedules.graphql, AgentsGraphMutationTests, SchedulesGraphMutationTests. No alias, no migration. Also in the work-verbs lane 01M9ASB00E (D2 changes: no external null/empty; "a model sees only its own runs" stays, from the ToolContext). Then tell Extras "no use left" by name. #surface