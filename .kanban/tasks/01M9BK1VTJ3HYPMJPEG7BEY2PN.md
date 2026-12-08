---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bvv4f75e6btt6rr7w1b99h
  text: '2026-12-08: done in 49d623c (pushed with 0b14635). The Extras update forced Router 3c9e513, which has SessionEvent.toolsChanged; the demo switch in Examples/agents-demo/DemoModes.swift shows no line for it, the same as for the other system events.'
  timestamp: 2026-12-08T22:19:31.175974+00:00
position_column: done
position_ordinal: ffd680
title: 'Next Router pin (>= 32a832ea): SessionEvent.toolsChanged breaks the demo switch'
---
From Router 2026-12-08: Router main 32a832ea (card ^a3vfntc, replaceTools) adds `SessionEvent.toolsChanged(names: [String])`. It BREAKS the exhaustive switch at Examples/agents-demo/DemoModes.swift:241: add one arm, for example `case .toolsChanged(let names): print("tools changed: \(names)")`. Check for any other exhaustive switch on SessionEvent in Sources and Tests (grep `case .runSettled` and similar). Additive and needing nothing now: RoutedSession.replaceTools(_:), RouterSessionDirectory.replaceTools(_:of:), LanguageModelSessionBackend.appliesReplacedTools (default false), ToolReplacementError.backendKeepsItsTools. Do it at the next Router pin move; not before (the current pin is 2d2fedbd). #pins