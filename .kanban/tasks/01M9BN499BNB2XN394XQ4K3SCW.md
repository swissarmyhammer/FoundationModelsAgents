---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bnbamm1e09zp872afd1kq3
  text: '2026-12-08, Router asked for the same (its card ^xptr5q7, the delegation hint). The Router counts a tool call by its RESOLVED operation through WitnessedToolCall.operation and OperationLookup.describing(tool)?.operationDescriptor(for:) (Extras 3f5d137). Test: the short form `start` and the synonyms `run agent` and `use agent` resolve to `start agent`. Multitool does the same for its noun tools. Send the id to the Router.'
  timestamp: 2026-12-08T20:26:01.748322+00:00
position_column: done
position_ordinal: ffd580
title: AgentsTool and SchedulesTool give operationDescriptor(for:) (OperationDescribing)
---
Coordinator 2026-12-08, a gap that the Router found: the real AgentsTool is NOT OperationDescribing, so Extras' shared OperationLookup (Extras 3f5d137, `operationDescriptor(for:)`) answers `.notAnOperationTool` for it. Effects: the Router's delegation hint does not count a short `start` sent to the agents tool, and the rule gate cannot get the exact operation of an agents call (it fails closed on the tool name: safe, but not exact).
DO: AgentsTool (and SchedulesTool, if it is the same) conforms to OperationDescribing and gives `operationDescriptor(for:)` through its OWN resolver (AgentsTool.resolvingOp and the OperationResolver). The short form (`start`), each verb synonym, and the family (start = run = use; read = fetch = open) resolve to the declared `verb noun` (`start agent`). One test for each form, plus unknown ops, plus a call that names two agents. Check that the pinned Extras has OperationLookup / OperationDescribing (3f5d137 or newer); if not, it needs an Extras pin move.
Send the id to foundationmodelsrouter-80, foundationmodelsacpagent-76 and the coordinator. Order: after the restore-test cause (01M98WNJ0K), before the exposure follow-ups. #surface