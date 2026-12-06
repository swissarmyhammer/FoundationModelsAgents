---
assignees:
- claude-code
position_column: done
position_ordinal: ffac80
title: 'Integration tests: compare transcript events by their position, not by seq'
---
`LiveRecording.readsPost(_:beforeFinalAnswerIn:)` in `IntegrationTests/Tests/AgentsIntegrationTests/Support/LiveRecording.swift` compares `seq` of two transcript events. `TranscriptEvent` of the Router has no `seq`, thus the nested package does not compile with the newest Router.

## Work
- Compare the positions in the array of `events(in:)`. The array has the order of the file, and the Router only appends to the file.
- Use the first index of the prompt that carries the post, and the last index of the response.
- Correct the doc comment.

## Acceptance Criteria
- [ ] No Swift file of this repository uses `seq` of a transcript event.
- [ ] The nested package compiles with a Router that has no `seq`.

## Tests
- [ ] `swift build --build-tests --package-path IntegrationTests` passes.
- [ ] The live test in `LiveNestedTests.swift` that calls `readsPost` passes.