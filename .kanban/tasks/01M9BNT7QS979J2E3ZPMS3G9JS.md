---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bntypn3kep291hncswjzk9
  text: '2026-12-08, Router confirmed: card ^q0w77mc, in work. The defect is WIDER than the entry: unregister(_ id:) also removes the held fork, the recap job and the pending deliveries by id, and marks the id as suspended, and all of these hit the restored session. Fix: unregister acts only when the entry holds the closing session (or a session that is gone), with Router tests for two lives with one id. The Router sends the id; then pin it and add our race test.'
  timestamp: 2026-12-08T20:34:33.813151+00:00
position_column: todo
position_ordinal: a880
title: 'Router: a closing old session unregisters the restored session of the same id (add our race test at the fix)'
---
2026-12-08, found in 01M98WNJ0K. Router RoutedSessionActorClosing.close() calls sessionDirectory.unregister(id), and RouterSessionDirectoryRegistration.unregister(_:) removes entries[id] with no identity check. So the close of an OLD first life removes the directory entry of the NEWER restored session with the same id. Red (deterministic, failed at once): restore a chain, check that the leaf id entry is the restored session, cancel the first-life leaf, and after its end the entry is gone. Sent to the Router with the test at /tmp/sah-shared/agents-router-race/router-race-test.swift and the fix proposal (unregister only when the entry holds the closing session). At the Router pin with the fix, add that test to RestoreEndToEndTests (it is not committed now, because it fails until the Router fix). #bug #restore