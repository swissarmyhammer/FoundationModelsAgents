---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m98yqp303dawed00h75c528n
  text: '2026-12-07, the coordinator: Skills loses comments too (SkillFileText.changed rebuilds with Yams). So the line edit goes into Extras as the one implementation, with the schedule writer of S2 as the base. This card WAITS for the Extras id; then the schedule writer and the agent writer both move to the Extras form. No second copy here.'
  timestamp: 2026-12-07T19:12:20.576993+00:00
position_column: todo
position_ordinal: '9180'
title: 'edit agent keeps each comment of the frontmatter: one shared line edit with the schedule writer'
---
Decided by the coordinator (2026-12-07). Today an `edit agent` loses each comment of the frontmatter: AgentFileText rebuilds the frontmatter with Yams. That is a loss of what the person wrote. The schedule writer (S2, ScheduleFileText) changes only the lines of the changed keys.

Work: the agent writer gets the same line edit, with ONE shared implementation (not a second copy). A test shows that an edit of one key leaves each other byte of the file as it was.

WAIT before the agent part: the coordinator asks Skills and Rules if their writers lose comments too. If they do, the line edit goes into Extras, and the coordinator says so before this card is built.

## Acceptance Criteria
- [ ] One line-edit implementation serves the agent writer and the schedule writer (or Extras, if the coordinator says so).
- [ ] A test: an edit of one key leaves each other byte of the file unchanged.
- [ ] Each new test red, then green.

#bug