---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9gcyee94617fxsdmhd828z3
  text: '2026-12-10, ACPAgent''s reading of the dump (its cards bzk6xe7, b4zf9hh): (1) stop awaits requestTask.value, whose reload → build hangs in a coordinated read of an agent file (FileCoordination.run; a local NSFileCoordinator that nobody can cancel). 5 tasks stay running there, and 12 cancelled tasks wait on rootAgent and load. Fix: a cancel path for build, load, reload and rootAgent (coordinator.cancel() through withTaskCancellationHandler, and CancellationError at once); stop must not wait without an end. (2) Possible root cause: about 92 live AgentReloadLoop forwarding tasks; ConflictVersionPresenter registers one NSFilePresenter for each root of each registry. If ended registries do not remove theirs, filecoordinationd asks every presenter on each read. Check removal at stop and deinit, with a test that N registries on one root go back to 0 presenters.'
  timestamp: 2026-12-10T16:35:23.209137+00:00
- actor: claude-code
  id: 01m9gcytnhex3758767pyz2j1g
  text: '2026-12-10, the coordinator''s order: (1) each ConflictVersionPresenter removed at stop and deinit, with a count test (N registries opened and stopped; the live count returns); report the count before the fix. (2) A cancel path in rootAgent, load, build and reload (coordinator.cancel() from a cancellation handler); stop ends in each case; red tests, no wall clock. (3) A presenter answers on its own queue and never waits on the registry; check for a deadlock with a reload. (4) Judge whether a plain read is right for an agent file that the app does not write; no change without the coordinator''s word.'
  timestamp: 2026-12-10T16:35:35.729420+00:00
position_column: done
position_ordinal: fff080
title: 'AgentRegistry.stopWatching never ends: AgentReloadLoop.stop hangs (app quit, project close)'
---
From the coordinator and TestudoApp, 2026-12-10: in a dump of a hung run, in cancelled tasks, `ProcessSchedules.stop` → `AgentRegistry.stopWatching` → `AgentReloadLoop.stop` never ends. For a person, that is the app's quit or a project's close that never finishes.

Work:
- `AgentReloadLoop.stop`, and each other stop of this package, ends when the loop has ended, when it was never started, and on a cancel. A red test for each case, with no wall-clock wait.
- Search Sources for each other wait in a stop or shutdown path that has no end (a bare continuation, or an `await` of a task that waits on a stream that nobody finishes). List each one on this card, and fix it.
- Tell testudoapp-a4, foundationmodelsacpagent-76 and the coordinator the main id.

TestudoApp sends the frames.

#bug