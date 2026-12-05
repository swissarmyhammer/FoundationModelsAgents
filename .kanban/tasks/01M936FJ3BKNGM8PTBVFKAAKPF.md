---
position_column: done
position_ordinal: ffa280
title: The demo switch handles SessionEvent.ruleDenied
---
FoundationModelsRouter 7bc06f96 added `SessionEvent.ruleDenied(OperationEvent)`. The switch in `lines(for:)` in `Examples/agents-demo/DemoModes.swift` has no default arm, thus it does not compile on the new Router main.

- [x] Add `.ruleDenied` to the arm that gives no line. A rule denial waits for no answer and never means "needs input" (D64).
- [x] `swift package update FoundationModelsRouter FoundationModelsExtras`, then `swift build --build-tests` with no error.