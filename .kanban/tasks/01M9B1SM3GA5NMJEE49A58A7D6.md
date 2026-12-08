---
assignees:
- claude-code
position_column: todo
position_ordinal: a680
title: FinalMessageTests.fastChildInTheSettlePeriodAnswersInBand waits on real time
---
2026-12-08: the test failed one time in a full run (3 issues) at a load average of about 48. It mounts the root with `inlineSettleGrace: ToolMount.defaultInlineSettleGrace` (a real time period of the Router) and expects the fast child to end inside it. Under load the child ends after the grace, so the answer goes as mail. Rule of the user: make it deterministic, with no repeat runs. Give the test a seam: an inline settle grace that ends on an event of the test (a gate that the test opens after the child's final message), or a clock of the Router that the test moves. Ask the Router if ToolMount has a clock seam for the settle grace. #test #bug