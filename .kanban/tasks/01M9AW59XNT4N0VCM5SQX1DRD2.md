---
assignees:
- claude-code
position_column: done
position_ordinal: ffc880
title: Check skills/monitor/SKILL.md (skills tool-surface 0c1f7ac) against the schedules endpoint
---
Coordinator 2026-12-08, low priority. The skills repo draft branch `tool-surface` (0c1f7ac) `skills/monitor/SKILL.md` uses schedules through `graphql`, group `schedules`: add, list, show, update with enabled, trash, startSchedule. Check each GraphQL document against the schedules endpoint in the group form (Extras SHARED-SURFACES 035050d part 4): is `startSchedule` the name in the group; which field gives the next firings; is cancel = trash. Send the corrections as text to the coordinator. #schedule