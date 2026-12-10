---
assignees:
- claude-code
position_column: todo
position_ordinal: a080
title: A test-only count of live reload loops, for a host's exit test
---
From ACPAgent, 2026-12-10. To prove that the host leaves no agent registry running after an agent's shutdown (TestudoApp's dump had about 92 live reload loops; Agents does not leak them, 749c3b1), ACPAgent's exit test needs a process-wide count: `@_spi(Testing) public static var liveRegistryCount: Int` on AgentRegistry (the registries that are watching), or a count of live reload loops. It is equal before an agent starts and after its shutdown.

Work: a thread-safe process-wide count of live AgentReloadLoop instances (up at the start of follow or watch, down at stop and at deinit), exposed as `@_spi(Testing) public static var liveReloadLoopCount: Int` on AgentRegistry. The name says what it counts. Test: start and stop N registries, and the count returns to its first value; a registry that is released with no stop also brings it down. Tell ACPAgent the main id.

#test