---
assignees:
- claude-code
depends_on:
- 01M974KCEZ96XESQH2STXJB9HE
position_column: todo
position_ordinal: '8880'
title: 'S1 Schedule item and file: ScheduleDefinition, SCHEDULE.md reader, rules, layer scan, catalog build'
---
From the design card 01M98GH6T7Y2SSYXH546E1SVBP. A schedule is `<layer>/schedules/<id>/SCHEDULE.md` in the user or project layer. Frontmatter: title, schedule, scheduleText, timeZone, agent (default `default`), until, count, enabled, tags, folder, machine, notify. Body: the prompt. Use the layer scan, frontmatter reader, rules and diagnostics of agents as the pattern.

## Acceptance Criteria
- [ ] A catalog of schedules is built from the merged user and project layers.
- [ ] Each field is read; a bad field gives a diagnostic, not a crash.
- [ ] Each new test is proved red, then green.

#schedule