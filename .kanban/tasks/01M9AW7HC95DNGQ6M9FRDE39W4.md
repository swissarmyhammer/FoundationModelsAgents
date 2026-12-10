---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9fs13078ecwxggmc5a1gz7p
  text: '2026-12-10: ToolContext has no session folder (only sessionID, parentSessionID, rootSessionID, toolOutputFolder); the tool''s folder comes from the host via SchedulesTool.make(sessionFolder:), and the endpoint has sessionFolder: nil (SchedulesGraph.swift:140). The tool does not default notify. Recommended to the coordinator: (a) Extras adds ToolContext.workingDirectory, set by the Router from SessionConfiguration.workingDirectory; (b) the shared addRequest defaults notify to ToolContext.current?.sessionID; (c) ship the notify default now, and the folder default after (a) lands.'
  timestamp: 2026-12-10T10:47:18.279778+00:00
- actor: claude-code
  id: 01m9fs29abj0kdw17gpcgbdrv9
  text: '2026-12-10, the Router (card ^jbvw7sk): a child session''s working directory is its OWN configuration''s value. The Router fills ToolContext.workingDirectory at each site (root, ambient, run control, spawn, fork, restore). Extras'' childSite must take the child''s own folder (the Router asks Extras). SessionConfiguration.workingDirectory becomes REQUIRED in the same break. Agents already states each run session''s folder (AgentSessionMaker.swift:91), so the child-run folder is right; the other SessionConfiguration sites (example, tests, IntegrationTests, AgentRun.swift restore) will state theirs on the branch. Waiting for the Extras and Router heads.'
  timestamp: 2026-12-10T10:47:57.515302+00:00
- actor: claude-code
  id: 01m9ftd835fm87pxmf47vkxvw9
  text: '2026-12-10: part (b) DONE. The shared add request gives `notify` = ToolContext.current?.sessionID when the input gives none; a stated notify wins; no ToolContext gives none. Tests for each door (tool as a model, composed group as a model, direct endpoint as a model, a person''s call). Full run 1647. Part (a), the folder default, waits for Extras'' ToolContext.workingDirectory: ToolContext has no session folder today (only sessionID, parent and root ids, and toolOutputFolder), and the endpoint builds its tool context with sessionFolder nil (SchedulesGraph.swift:140).'
  timestamp: 2026-12-10T11:11:25.285808+00:00
- actor: claude-code
  id: 01m9ftm089a3f82fbd1gx4md7z
  text: '2026-12-10: Extras `working-directory` c4d09aa (on main 5a36391, held for the window): ToolContext.workingDirectory; `workingDirectory:` required on MountSite''s public inits, ToolContext(sessionID:...) and childSite(...). The Agents sites: Sources AgentRun.swift:421, AgentRunner+Endpoint.swift:13, and 12 test lines (the list is /tmp/sah-shared/extras-working-directory-breaks.md; skip its .build lines). Part (a): prepare on branch `working-directory` with the folder default from ToolContext.current?.workingDirectory, after 01M98E5PD5, and wait for the Router''s head.'
  timestamp: 2026-12-10T11:15:06.633483+00:00
- actor: claude-code
  id: 01m9g09wvfbrp9hfd00etjpvz4
  text: '2026-12-10: the Router''s side is ready: branch `working-directory` b64fd89e99db92525ca9d7502059cb5ace3414f1 (on Router main b39f5db4; Extras `working-directory` c4d09aa). Each ToolContext carries the session''s OWN folder; a child of a live call gets its own through childSite. SessionConfiguration(workingDirectory:), makeSession(...workingDirectory:...) and makeGuidedSession are REQUIRED (nil on purpose). Router''s list of Agents sites: Tests RestoreRefusalTests.swift:97, ScriptedProfileTests.swift:27, Support/AgentRunHarness.swift:218. Both heads ready: prepare branch `working-directory` after 01M98E5PD5.'
  timestamp: 2026-12-10T12:54:26.927526+00:00
position_column: done
position_ordinal: ffee80
title: addSchedule from a model gives notify and folder of the model's session by default
---
Coordinator decision 2026-12-08: the tool operation `add schedule` goes at step 5, so its defaults must not be lost. When a MODEL calls addSchedule through `graphql` (ToolContext.current is set; Multitool confirmed it reaches the resolver), the schedules resolver gives `notify` = the session of the model and `folder` = the folder of that session by default (for a user-layer schedule), as the tool does (SchedulesToolContext sessionFolder / the session default). A call of the app or the tunnel (no ToolContext) gets no default, as today. A value in the input wins. Check what ToolContext gives for the folder of the session (working directory?) and use the same source as the tool. Tests: model call -> notify and folder default; no ToolContext -> none; stated input wins. Additive, so it can come before step 3. #schedule