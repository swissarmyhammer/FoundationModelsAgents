---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bntypn3kep291hncswjzk9
  text: '2026-12-08, Router confirmed: card ^q0w77mc, in work. The defect is WIDER than the entry: unregister(_ id:) also removes the held fork, the recap job and the pending deliveries by id, and marks the id as suspended, and all of these hit the restored session. Fix: unregister acts only when the entry holds the closing session (or a session that is gone), with Router tests for two lives with one id. The Router sends the id; then pin it and add our race test.'
  timestamp: 2026-12-08T20:34:33.813151+00:00
- actor: claude-code
  id: 01m9brbfqzzqx06127c520859q
  text: '2026-12-08, Router: the fix is on branch unregister-identity 508c6bf7, in review; the main id follows. A close changes the directory only when the entry holds the CLOSING session, or when the entry''s session is gone. Our scenario (suspend all, restore the leaf, the old leaf closes) is a Router test and passes. The Router found one more case of the same kind (card ^2ej3tnk): a restore DURING a Move to Trash can still lose the restored entry, because takeTrashed removes by id after an await. At the Router pin with the fix, add our race test (/tmp/sah-shared/agents-router-race/router-race-test.swift), and the toolsChanged arm of card 01M9BK1VTJ (Router >= 32a832ea).'
  timestamp: 2026-12-08T21:18:32.703441+00:00
- actor: claude-code
  id: 01m9btnxd73m5d51e5w7cg5qtv
  text: '2026-12-08, the Router fix is on Router MAIN 780951e4 (^q0w77mc). A close changes the directory only when the entry holds THAT session, or a session that is already gone; the restored session keeps its entry, held fork, recap job, deliveries and suspend mark. Router full suite 3821 + 65 + 19, 0 failures. NEXT, after the OperationDescribing lane on main: ONE Router pin move to 780951e4 or newer (root and IntegrationTests). With it: (1) add our race test to RestoreEndToEndTests (red at 2d2fedbd, green at 780951e4); (2) the toolsChanged arm of card 01M9BK1VTJ (Examples/agents-demo/DemoModes.swift:241), because 780951e4 is newer than 32a832ea; (3) check the other Router breaks since 2d2fedbd.'
  timestamp: 2026-12-08T21:59:11.527515+00:00
position_column: done
position_ordinal: ffd780
title: 'Router: a closing old session unregisters the restored session of the same id (add our race test at the fix)'
---
2026-12-08, found in 01M98WNJ0K. Router RoutedSessionActorClosing.close() calls sessionDirectory.unregister(id), and RouterSessionDirectoryRegistration.unregister(_:) removes entries[id] with no identity check. So the close of an OLD first life removes the directory entry of the NEWER restored session with the same id. Red (deterministic, failed at once): restore a chain, check that the leaf id entry is the restored session, cancel the first-life leaf, and after its end the entry is gone. Sent to the Router with the test at /tmp/sah-shared/agents-router-race/router-race-test.swift and the fix proposal (unregister only when the entry holds the closing session). At the Router pin with the fix, add that test to RestoreEndToEndTests (it is not committed now, because it fails until the Router fix). #bug #restore