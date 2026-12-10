---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9gtsvm26jj5dssnqkv3zfwk
  text: 'Research: AgentsToolContext is a struct, thus Swift cannot hold it weakly. The notices task needs only the grant rule of the context (allowed names, own agent id), so it will hold that value and no reference at all. AgentSearch belongs to the runner (all tools of the runner share it); its task holds the index, which will be weak. A search calls index.update() itself, thus a stopped follow only drops the early embed. Other follow tasks: ScheduleRunner, AgentReloadLoop and commandUpdates already hold their owner weakly; AgentChangeFeed and RunChangeFeed hold only a change log; SchedulesGraph.follow holds ScheduleRunner and its feed strongly (server scope, not a session tool).'
  timestamp: 2026-12-10T20:37:32.930484+00:00
- actor: claude-code
  id: 01m9gvpgn0959t1ahzxggnzysj
  text: |-
    ### implement — changed
    - evidence: `public func stopFollowing() async` on AgentsTool (Tool/AgentsTool.swift). New: Tool/AgentStartRule.swift, Tests/FoundationModelsAgentsTests/AgentsToolStopFollowingTests.swift. Changed: Tool/AgentCatalogNotices.swift, Tool/AgentSearch.swift, Tool/AgentsToolContext.swift, Run/TaskEndWait.swift, docc/DelegatingWithTheAgentsTool.md. Red: 4 tests, 6 issues, no hang. Green: 4/4. Full `swift test` (remote): exit 0, 1672 tests in 198 suites, 2 known issues (KnownProblemTests, intended).
    - The notices task holds no context at all (the context is a struct, so a weak reference is not possible); it holds the value AgentStartRule. The search task holds its index weakly.
    - Not covered by a test: the return of stopFollowing() on a cancel of the caller. A test of it can only hang when it fails. It uses the shared TaskEndWait.
    - Other task of the same form: SchedulesGraph.follow (server scope), new card ^5y773p0.
    - next: review, commit, then tell ACPAgent the main id. Its session close calls `await agents?.tool.stopFollowing()`.
  timestamp: 2026-12-10T20:53:11.968119+00:00
- actor: claude-code
  id: 01m9gwf3xwfe1wsvqzbvnrs2sx
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (commit d78f7f0): 0 findings, 0 confirmed, 0 refuted; 7 attempted, 0 failed. 7 files reviewed. Not reviewed: 6 `.kanban/` files (.reviewignore) and `Sources/FoundationModelsAgents/FoundationModelsAgents.docc/DelegatingWithTheAgentsTool.md` (no validator matches it). No prior findings on the card.
    - next: card moved to done. Still open from the card work: tell ACPAgent the main id.
  timestamp: 2026-12-10T21:06:38.140767+00:00
- actor: claude-code
  id: 01m9gwfdp2y24et54ygdcetsgk
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — AgentsTool.stopFollowing(); the follow tasks no longer hold the context
    - test: green — swift test, 1672 passed (2 known issues); root and IntegrationTests builds
    - commit: d78f7f0
    - review: clean — 0 findings
  timestamp: 2026-12-10T21:06:48.130197+00:00
position_column: done
position_ordinal: fff280
title: 'AgentsTool.stopFollowing(): the follow tasks of the tool no longer hold a closed session''s graphs'
---
From ACPAgent lane H, 2026-12-10. `Tool/AgentCatalogNotices.swift` `init(context:known:reloads:)` starts `following = Task { … context.canStart … }`, which holds the tool context STRONGLY: through it AgentRunner → AgentEnvironment → the run tools → the host's `sah` registry and each group graph. Its deinit only cancels the task and does not await it, so all of that stays alive until the task ends later. AgentSearch has a follow task of the same form. (ACPAgent's probe: the last release of the runner is the end of that task.) The same at a1b38b6 and at 749c3b1.

Work:
- `public func stopFollowing() async` on AgentsTool: cancel the follow tasks of AgentCatalogNotices and AgentSearch and AWAIT their end, with an end on a cancel of the caller (TaskEndWait).
- Hold the context WEAKLY in those tasks, so a release with no stopFollowing() also frees it.
- Test: after `stopFollowing()` returns, the context and the runner are released (weak references are nil). Red then green. A second test: the release of the tool with no stop also frees them once the task sees the cancel.
- Tell ACPAgent the main id; its session close calls `await agents?.tool.stopFollowing()`.

#bug