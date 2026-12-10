---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9frzze8g6xhd35q9vxs268t
  text: '2026-12-10, the coordinator (note 50): prepare this card on branch `step5-old-tools` after 01M9AW7HC9: the old direct-tool code goes, and the docs follow. Send ACPAgent and testudoapp-a4 the lines that change at the release. Merge only when the coordinator releases step 5. Agents does not depend on Multitool, so "tested against Multitool a7a795e6" means the Agents suite passes; ask the coordinator whether a Multitool check is wanted.'
  timestamp: 2026-12-10T10:46:41.864913+00:00
- actor: claude-code
  id: 01m9fs07qr360j5g6vrzk6ve1c
  text: '2026-12-10, the coordinator: the Agents suite on the branch is enough. No Multitool build. Send Multitool, ACPAgent and testudoapp-a4 the list of each use of the old direct tools that goes; each package checks its own side at the release.'
  timestamp: 2026-12-10T10:46:50.360585+00:00
position_column: todo
position_ordinal: 9f80
title: 'Step 5: the old direct agents and schedules tools go; docs follow'
---
Tool plan step 5 (HELD; with ACPAgent and Multitool). The schedules tool is no model tool; the agents noun tool comes from the one mount with op in {search, start, check, send, cancel, send caller}. Remove what this package keeps only for the old direct tools (hand-written tool descriptions that the generated text replaces), update docc DelegatingWithTheAgentsTool.md and FoundationModelsAgents.md, and the tests. Parent: 01M9AS4XQC. #surface