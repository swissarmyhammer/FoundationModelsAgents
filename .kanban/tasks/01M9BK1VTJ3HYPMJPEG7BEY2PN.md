---
assignees:
- claude-code
position_column: todo
position_ordinal: a580
title: 'Next Router pin (>= 32a832ea): SessionEvent.toolsChanged breaks the demo switch'
---
From Router 2026-12-08: Router main 32a832ea (card ^a3vfntc, replaceTools) adds `SessionEvent.toolsChanged(names: [String])`. It BREAKS the exhaustive switch at Examples/agents-demo/DemoModes.swift:241: add one arm, for example `case .toolsChanged(let names): print("tools changed: \(names)")`. Check for any other exhaustive switch on SessionEvent in Sources and Tests (grep `case .runSettled` and similar). Additive and needing nothing now: RoutedSession.replaceTools(_:), RouterSessionDirectory.replaceTools(_:of:), LanguageModelSessionBackend.appliesReplacedTools (default false), ToolReplacementError.backendKeepsItsTools. Do it at the next Router pin move; not before (the current pin is 2d2fedbd). #pins