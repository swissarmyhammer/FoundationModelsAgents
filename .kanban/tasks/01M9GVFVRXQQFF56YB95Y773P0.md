---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9gyb4a08hxr8tvcm9r0pxef
  text: 'Research and decision: weak captures only, no awaited stop. The card asks for the release, the endpoint has the server scope, and no caller in this repository needs to await its end, so no new public API. The pattern is that of AgentSearch: subscribe to the streams in `init`, and let the task hold its owner weakly. `ScheduleRunner`''s own follow task and timer already hold it weakly. The only strong holder to remove is the follow task of `SchedulesGraph.init`.'
  timestamp: 2026-12-10T21:39:24.608686+00:00
- actor: claude-code
  id: 01m9gz1rm7cm7nrya7bhza6q6q
  text: |-
    ### implement — changed
    - evidence: `ScheduleGraph/SchedulesGraph.swift` (the follow task holds the runner and the feed weakly; `init` subscribes to `runner.changes` and `registry.onReload` before it starts the task; `feed` is now internal so that a test can read it; no public API change). New `Tests/FoundationModelsAgentsTests/SchedulesGraphReleaseTests.swift`, 2 tests: red with 3 failed expectations and no hang, then green. Full run `swift test` (remote): exit 0, 1681 tests in 200 suites passed, 2 known issues (the "Known problem" suite).
    - note: the green result does not depend on task timing: in the first test no event arrives, thus the task never takes a strong reference; in the second the gated store holds the pass, thus the task cannot reach the feed. The red of the first test depends on the old task not having ended when the test reads the references. A `#expect` on the object itself dumps it when it fails, which gives the task time to end, thus the test reads both references into a `Bool` first.
    - not committed.
    - next: /review
  timestamp: 2026-12-10T21:51:46.311092+00:00
- actor: claude-code
  id: 01m9gzjmhwekecwv82aqrj6vp5
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (commit 4adb267): 0 findings, 0 confirmed, 1 refuted; 7 review tasks attempted, 0 failed, 0 skipped. 2 files reviewed; 4 `.kanban/` files excluded by `.reviewignore`. No earlier findings sections on the card.
    - next: none; card moved to done.
  timestamp: 2026-12-10T22:00:59.196778+00:00
- actor: claude-code
  id: 01m9gzjyf7dcasjfykh8qty455
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — the follow task of SchedulesGraph holds the runner and the feed weakly
    - test: green — swift test, 1681 passed (2 known issues); root and IntegrationTests builds
    - commit: 4adb267
    - review: clean — 0 findings
  timestamp: 2026-12-10T22:01:09.351961+00:00
position_column: done
position_ordinal: fff480
title: 'SchedulesGraph: its follow task holds the ScheduleRunner and its feed strongly until the cancel arrives'
---
Found during ^q72jb4m. `ScheduleGraph/SchedulesGraph.swift` `init(runner:machineName:)` starts `follow = Task { ... runner.changes ... registry.onReload ... runner.tick() ... feed.sync() }`. The task holds `runner`, `registry` and `feed` (which holds a SchedulesToolContext) strongly. `deinit` only cancels the task and does not await it, so a release of the endpoint does not release these at once.

The endpoint has the server scope, not the session scope, so the close of a session does not release it. ^q72jb4m did not change it.

Work: decide if a host needs an awaited stop of this endpoint, or only weak captures in the task. Add a test that shows the release with weak references and no sleep, red then green. #bug