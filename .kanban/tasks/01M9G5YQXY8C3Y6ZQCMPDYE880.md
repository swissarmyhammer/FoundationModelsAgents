---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9g6ajq063je38q1qs3m4xgj
  text: '2026-12-10: READY. Extras main 379c99a has `SchemaOnlyGraphQLEndpoint(name:version:scope:schema:fieldMarks:nameHints:)` (each parameter required; each call gets STORE_NOT_BOUND). Test each group with `#expect(await GraphQLSchemaOnlyGroupCheck.problems(schemaOnly: try X.schemaOnlyGroup(), live: X.catalogGroup).isEmpty)`. Start after the working-directory merge is pushed.'
  timestamp: 2026-12-10T14:39:40.768152+00:00
position_column: done
position_ordinal: ffef80
title: A schema-only form of the agents and schedules groups (step 5, additive)
---
From the coordinator, 2026-12-10 (/tmp/sah-shared/schema-only-group.md). After step 5 there is one endpoint `sah`, and the agent composes its full schema one time at start, before a session exists.

Work, after Extras gives `SchemaOnlyGraphQLEndpoint(name:version:scope:schema:fieldMarks:nameHints:)` and its compare helper (Extras sends the id):
- `public static func schemaOnlyGroup() throws -> GraphQLCatalogGroup` for BOTH groups, `agents` and `schedules`: the same schema text, field marks, fields, feeds and name hints as `catalogGroup`, with no store opened, no runner, no task started and no file read. SchedulesGraph needs a runner and starts tasks today; the schema-only form must not.
- A test proves that each pair is equal (the schema text, each mark, the hints), with the Extras compare helper.
- Additive: to `main` when green. Append the main id to /tmp/sah-shared/schema-only-group.md and tell foundationmodelsacpagent-76 and the coordinator.

#surface