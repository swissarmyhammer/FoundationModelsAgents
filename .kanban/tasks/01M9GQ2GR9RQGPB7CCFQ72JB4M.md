---
assignees:
- claude-code
position_column: todo
position_ordinal: a180
title: 'AgentsTool.stopFollowing(): the follow tasks of the tool no longer hold a closed session''s graphs'
---
From ACPAgent lane H, 2026-12-10. `Tool/AgentCatalogNotices.swift` `init(context:known:reloads:)` starts `following = Task { … context.canStart … }`, which holds the tool context STRONGLY: through it AgentRunner → AgentEnvironment → the run tools → the host's `sah` registry and each group graph. Its deinit only cancels the task and does not await it, so all of that stays alive until the task ends later. AgentSearch has a follow task of the same form. (ACPAgent's probe: the last release of the runner is the end of that task.) The same at a1b38b6 and at 749c3b1.

Work:
- `public func stopFollowing() async` on AgentsTool: cancel the follow tasks of AgentCatalogNotices and AgentSearch and AWAIT their end, with an end on a cancel of the caller (TaskEndWait).
- Hold the context WEAKLY in those tasks, so a release with no stopFollowing() also frees it.
- Test: after `stopFollowing()` returns, the context and the runner are released (weak references are nil). Red then green. A second test: the release of the tool with no stop also frees them once the task sees the cancel.
- Tell ACPAgent the main id; its session close calls `await agents?.tool.stopFollowing()`.

#bug