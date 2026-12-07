---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m992k9wq92aggpexxeb5egrq
  text: 'Pins of the run that hung (ACPAgent branch wip/step-3, 236ba7ed and after): Agents 78a09b4, Extras fa272f1, registry d00b50a, Router 48d6c00d, Multitool d36bf526, Rules d8053fe, Skills 416f233, Marketplaces edc3ea3, Kanban b81a84f, ACP f7fc2aa, swift-sdk a8a0126, FolderWatch d221fb6. On ACPAgent main (Agents b60bdf1) the test passes: the change is in Agents b60bdf1..78a09b4, or in how ACPAgent calls it after the move (or in Router).'
  timestamp: 2026-12-07T20:19:51.319063+00:00
- actor: claude-code
  id: 01m992kw9fdx3ja11kxh3wnyr2
  text: 'First read (no build): `AgentRunner.restoreChild` did not change between b60bdf1 and 78a09b4. The only change of AgentRunner.swift in that range is 3ab67a6 (the limit of concurrent runs and of kept records is gone; it adds no wait). The waits inside restoreChild are `withSetup` (no wait of its own) and `AgentRun.restore` (the restore of the session through the Router). The Router pin also differs between ACPAgent main and wip/step-3 (Router 48d6c00d there). Next: the sample of ACPAgent, to see the frame below restoreChild; then the ACPAgent test and the gate test here.'
  timestamp: 2026-12-07T20:20:10.159871+00:00
position_column: todo
position_ordinal: '9280'
title: Restore of a fork hangs in AgentRunner.restoreChild (ACPAgent aLauncherRestoreOfAForkRestoresTheChildOfTheFork)
---
From the coordinator (2026-12-07). In ACPAgent step 3 (its suite on Agents 78a09b4), `ResumeNestedSessionsTests.aLauncherRestoreOfAForkRestoresTheChildOfTheFork` (Tests/FoundationModelsACPAgentTests/ResumeNestedSessionsTests.swift in FoundationModelsACPAgent) HANGS in both full runs; the sample shows the wait in `AgentRunner.restoreChild`. Two of two: deterministic. ACPAgent checks it on Agents 67d4183 first and sends the sample and the open tests.

Possible relation: the closed restore card 01M974KCEZ96XESQH2STXJB9HE (cause not found; six gate orders tested; none had a fork between the parent and the child).

Work after the S3 push:
1. Read the ACPAgent test; say which order of events it makes that the six gate orders do not (a fork between the parent and the child).
2. Write the same case as a gate test in Agents: it must hang or fail on the code of today (a red step that cannot hang the build slot: end it on the end of a run, not a clock; take a sample if a run hangs).
3. If the cause is in ACPAgent's use of the API after the move, say exactly what changed (a call that must now be awaited, an id that changed).

## Acceptance Criteria
- [ ] The order of events is named, and a gate test in Agents shows it.
- [ ] The cause is fixed where it is (here or in ACPAgent), with red then green.

#bug