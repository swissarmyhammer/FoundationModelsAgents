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
- actor: claude-code
  id: 01m9gc87dyac753an0fx2fsr1b
  text: '2026-12-10: prepared on `step5-old-tools` c3ef86e (on main 10dff78), pushed and not merged. Full run 1655 tests; IntegrationTests builds; review clean. SchedulesTool is no longer a model Tool (the same change as Rules 87d892d); the operations and the group stay. AgentsTool needs no change. Host uses that go: none in Multitool 022118f6, ACPAgent ff2295dd or TestudoApp 341c675b; all three and the coordinator are told. Merge at the coordinator''s release of step 5.'
  timestamp: 2026-12-10T16:23:15.134638+00:00
- actor: claude-code
  id: 01m9gzjzqrfamahnt8eyc96n9b
  text: |-
    ### finish — stuck
    - evidence: the work is prepared on `step5-old-tools` c3ef86e; the coordinator's order is to merge only when the coordinator releases step 5. /finish did not merge it. Note: main moved after c3ef86e, so the branch needs main merged in and a new test run at the release.
    - next: the coordinator releases step 5.
  timestamp: 2026-12-10T22:01:10.648052+00:00
- actor: claude-code
  id: 01m9jecpzsa3c1ytfd2epv657f
  text: |-
    ### finish — stuck
    - evidence: 2026-12-11, checked step5-id-round.md: the coordinator did not open the step 5 window yet. The work is ready on `step5-old-tools` 36e9b6c2 (pushed; pins of the step 5 set; 1678 tests pass, 2 intended known issues; IntegrationTests builds, not run). It replaces the state c3ef86e of the earlier comment.
    - next: at the release, merge into main (Package.resolved: keep the pins of the branch), then close this card and 01M9AS4XQC. The Extras gate fix (c4841c74) is a separate step after the window; do not pin it before.
  timestamp: 2026-12-11T11:39:08.153810+00:00
- actor: claude-code
  id: 01m9jpy482pp36tcqgrs2whdw9
  text: |-
    ### finish — clean
    - evidence: the user opened the step 5 window (DECISIONS.md, 2026-12-11 06:10). Merged into main at 5d18bf5; current main a53507a, CI success (build and test, integration). Last local full run 1679 tests, 2 intended known issues. Engine review: clean on c3ef86e (the card's work). The later changes (merge conflicts, pins, two test fixes, `executableSchema`) had no engine review: note 95 stops the sah review op until the user says otherwise; the conflicts were reviewed by hand.
    - next: none.
  timestamp: 2026-12-11T14:08:27.394022+00:00
position_column: done
position_ordinal: fff580
title: 'Step 5: the old direct agents and schedules tools go; docs follow'
---
Tool plan step 5 (HELD; with ACPAgent and Multitool). The schedules tool is no model tool; the agents noun tool comes from the one mount with op in {search, start, check, send, cancel, send caller}. Remove what this package keeps only for the old direct tools (hand-written tool descriptions that the generated text replaces), update docc DelegatingWithTheAgentsTool.md and FoundationModelsAgents.md, and the tests. Parent: 01M9AS4XQC. #surface