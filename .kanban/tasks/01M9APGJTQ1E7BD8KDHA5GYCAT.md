---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9apjzvathv4wk0kgymas8dr
  text: '2026-12-08 correction from the registry (through the coordinator): `id:<x>` already matches each item id, and `name` is SearchMetadata.Key.name, which agents and schedules give. Nothing is missing for the agent noun. The only new work: at the pin move that takes the registry helper `noun(_:id:name:)`, a schedule gives its agent through it (`agent.id`, `agent.name`, and `agent` = both). Tests: `id:` and `name:` find an agent and a schedule; `agent.id:`, `agent.name:` and `agent:` find a schedule.'
  timestamp: 2026-12-08T11:28:26.986292+00:00
- actor: claude-code
  id: 01m9aqnm178f13a4p04sexf2pg
  text: '2026-12-08, from the registry: the helper is on registry main 26fcbdd (pushed): `SearchMetadata.noun(_ noun: String, id: String, name: String?) -> [String: MetadataValue]` gives `<noun>.id`, `<noun>.name` (none when the name is nil or blank) and `<noun>` = [id, name]. Use in SchedulesToolItems: `values.merge(SearchMetadata.noun("agent", id: definition.agent, name: <display name of the agent from the catalog>)) { own, _ in own }` and remove the plain `"agent": .text(...)`. Waits for the coordinator''s one pin move (registry >= 26fcbdd).'
  timestamp: 2026-12-08T11:47:21.767302+00:00
position_column: todo
position_ordinal: '9880'
title: 'Search keys: `id` on each item, and `agent.name`/`agent.id` on a schedule'
---
User decision 2026-12-08 (through the coordinator): a reference to an agent in a search has the keys `agent.name` (display name) and `agent.id`; plain `agent:<text>` matches the name or the id. The agent noun itself has `name` and `id`.
Coordinator 2026-12-08: do NOT add them here. The registry (shared code) adds the key `id` for each searchable item, and one reference helper (`<noun>.name`/`<noun>.id` from a pair; plain `<noun>:<text>` matches either). WAIT for the registry's commit id.
At the pin move that takes it: a schedule gives its agent through that helper (ScheduleTool/SchedulesToolItems.swift:239, today `"agent": .text(definition.agent)`); test that `name` and `id` are the key names of an agent and a schedule, and that `agent.name`/`agent.id`/`agent:<text>` find a schedule. Red first. #search