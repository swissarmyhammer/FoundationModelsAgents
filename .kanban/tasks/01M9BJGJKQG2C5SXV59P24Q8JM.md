---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bjhdqv72txc0d0mr5yfkv1
  text: '2026-12-08, ACPAgent''s rule: SessionAgentResolution.catalogAgent(id:source:in:) (FoundationModelsACPAgent Sources/.../Agent/SessionAgentResolution.swift:192-203): "default" gives catalog.defaultAgent, else the builtin floor; another id must be catalog.definition(named:) and isUserInvocable. CORRECTION SENT: an OFF agent IS in the catalog (AgentCatalog.swift:18, definition(named:) gives it; only defaultAgent filters isEnabled), so the shared check also needs isEnabled. THE CHECK: a public function that gives the definition or a refusal reason. "default" gives defaultAgent or the built-in (never refused); another id gives in the catalog AND isEnabled AND isUserInvocable. firingDefinition and ACPAgent''s catalogAgent call it, and ACPAgent deletes its two guards.'
  timestamp: 2026-12-08T19:36:55.803145+00:00
- actor: claude-code
  id: 01m9bjqf7p736k2k1pfx5c6dtw
  text: '2026-12-08, ACPAgent lane L 70470b15 now checks isEnabled too, so its rule equals the shared check. A TEST NOTE from ACPAgent: an agent with `enabled: false` in its OWN layer is NOT in the catalog that ACPAgent builds in its test. Only an agent that is off in a farther layer stays in it (the AgentDefinition doc). Check the exact rule in AgentRegistry/AgentCatalog, and test both cases: an agent off in its own file, and one off by a farther layer.'
  timestamp: 2026-12-08T19:40:13.942384+00:00
position_column: done
position_ordinal: ffd280
title: 'ScheduleSessionRequest: the built-in default agent, a title, and one shared rule for the agent of a firing'
---
From ACPAgent (lane L d19cd1ae, its schedule host uses our ScheduleSessionStarter), 2026-12-08:
1. PRODUCT GAP: a schedule of the DEFAULT agent fails ("No agent has the name default. No agents are available.") when no layer has a root AGENT.md, because firingDefinition needs a catalog entry. Do: `ScheduleSessionRequest.agent: AgentDefinition?`, where nil means the built-in default agent, which the host composes as session/new does. Test: a schedule of the default agent with no root AGENT.md fires.
2. `ScheduleSessionRequest.title: String?`: the schedule's title, or its id. The host names the session with it.
3. ONE shared check for "may this agent be started by a firing": the same rule as the host session setup (a user must be able to start it: refuse an agent with user-invocable: false, and an agent that is off). firingDefinition and the host both call it. Find the rule of the session setup in ACPAgent, and put the one check in this package if it is the agent rule.
Doc: `.newFolder` = `<local>/schedules/folders/<schedule id>/` (one folder for each schedule, reused for each firing). Add it to the ScheduleFiringFolder doc.
This is a public API change; the ids go to ACPAgent. #schedule