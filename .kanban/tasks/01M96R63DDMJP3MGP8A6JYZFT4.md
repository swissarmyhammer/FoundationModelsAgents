---
assignees:
- claude-code
position_column: done
position_ordinal: ffb180
title: Remove the cap of the missed firings and the fixed cut of the last result
---
## What

- `Schedule/AgentScheduler.swift` `missedCountLimit = 10_000`: the count of the missed firings stops at the cap with no mark. Remove the cap. The count must be true.
- `Tool/AgentsToolScheduleText.swift` `shortResultLimit = 80`: `list schedules` cuts the last result at a number with no source. Use `ModelText.fitted` of FoundationModelsExtras (324dd2c or later) with the budget of the call. Thus a cut has a mark and uses the real room.

## Done when

- [ ] A gap of more than 10,000 firings gives the true count, and a test proves it.
- [ ] `list schedules` shows a full result when it fits, and marks a cut. Tests prove the two cases. #no-made-up-limits