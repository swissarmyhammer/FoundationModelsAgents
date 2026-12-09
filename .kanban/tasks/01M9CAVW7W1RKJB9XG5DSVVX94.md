---
assignees:
- claude-code
depends_on:
- 01M9C2DKDS1S9JC0GFBBTXMAJK
- 01M9BK6M6PXQWJPT3KD9SKFMKW
position_column: todo
position_ordinal: a580
title: A failed end mark still completes the caller's claim (the run stays unended on disk)
---
Coordinator decision 2026-12-08, from ACPAgent's fqdjsh5. Today AgentRun.conclude completes the caller's claim only AFTER markEnded. When the end mark of a restored child fails, a resumed root stays `running` with no end. CHANGE: the live caller's claim completes ALSO when the mark fails, with the mark error as its reason (a two-part coded error: a person message and a model correction); the run stays UNENDED on disk, so that a restore finds it. TEST with an injected mark error (gates, no time): the caller gets the end with the reason; the disk state is unended; a later restore finds the run. Order: after the field-marks lane (01M9C2DKDS) and the two-part-errors merge (01M9BK6M6P). Send the id to foundationmodelsacpagent-76. Related: RestoreEndToEndTests aFailedMarkStillGivesTheResult. #restore #bug