---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9gwhk7bxns7pde9jwvr72m6
  text: |-
    Research. `AgentReloadLoop` (Registry/AgentRegistry+Reload.swift) has one instance for each `AgentRegistry`. `follow` runs at each build; it starts tasks only from the `.waiting` phase. `watch` installs a watch only when the loop is not stopped. `stop()` and `deinit` share `halt()`. No task keeps a strong reference to the registry between reloads, thus a release runs the loop `deinit` at once.

    Design: a counter type with one process-wide instance, and a `@TaskLocal` current counter (the pattern of `FileCoordination.makeCoordinator`). A loop reads it in `init`. Thus a test counts only its own loops in a parallel run. The SPI reads the process-wide instance. A per-loop state (not started, live, ended) makes sure that the count goes down one time only.
  timestamp: 2026-12-10T21:07:59.339641+00:00
- actor: claude-code
  id: 01m9gxrbqxpnmrex2t576vt39f
  text: |-
    ### implement — changed
    - evidence: SPI `@_spi(Testing) public static var liveReloadLoopCount: Int { get }` on `AgentRegistry`. 3 files: Sources/FoundationModelsAgents/Registry/LiveReloadLoopCounter.swift (new), Sources/FoundationModelsAgents/Registry/AgentRegistry+Reload.swift, Tests/FoundationModelsAgentsTests/LiveReloadLoopCountTests.swift (new). Red: `swift test --filter LiveReloadLoopCountTests`, 7 tests, 6 failed on a count of 0 (the seventh asserts 0). Green: 7 of 7. Full: `/tmp/sah-build-remote swift test`, exit 0, 1679 tests in 199 suites passed, 2 known issues (the deliberate ones of `KnownProblemTests`).
    - note: a registry with no watch service is also in the count, from its first load, because its loop follows.
    - next: review, then commit. After the commit, tell ACPAgent the main id (the card asks for it; no commit was made in this step).
  timestamp: 2026-12-10T21:29:09.629737+00:00
- actor: claude-code
  id: 01m9gy7749s90gyqevspmvetr7
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (commit 4d39104). findings 0, confirmed 0, refuted 0; 7 review tasks attempted, 0 failed, 0 skipped. 3 files reviewed; 4 files under .kanban/ excluded by .reviewignore. No prior review findings on the card.
    - next: card moved to done. The card asks to tell ACPAgent the main id; this step did not do that.
  timestamp: 2026-12-10T21:37:16.425527+00:00
- actor: claude-code
  id: 01m9gy7fsvpf2y35tqxacyyphw
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — @_spi(Testing) AgentRegistry.liveReloadLoopCount
    - test: green — swift test, 1679 passed (2 known issues); root and IntegrationTests builds
    - commit: 4d39104
    - review: clean — 0 findings
  timestamp: 2026-12-10T21:37:25.307163+00:00
position_column: done
position_ordinal: fff380
title: A test-only count of live reload loops, for a host's exit test
---
From ACPAgent, 2026-12-10. To prove that the host leaves no agent registry running after an agent's shutdown (TestudoApp's dump had about 92 live reload loops; Agents does not leak them, 749c3b1), ACPAgent's exit test needs a process-wide count: `@_spi(Testing) public static var liveRegistryCount: Int` on AgentRegistry (the registries that are watching), or a count of live reload loops. It is equal before an agent starts and after its shutdown.

Work: a thread-safe process-wide count of live AgentReloadLoop instances (up at the start of follow or watch, down at stop and at deinit), exposed as `@_spi(Testing) public static var liveReloadLoopCount: Int` on AgentRegistry. The name says what it counts. Test: start and stop N registries, and the count returns to its first value; a registry that is released with no stop also brings it down. Tell ACPAgent the main id.

#test