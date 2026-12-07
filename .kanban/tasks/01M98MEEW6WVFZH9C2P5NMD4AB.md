---
assignees:
- claude-code
depends_on:
- 01M98MEB3EHFT7Y89RRSFY2WBB
position_column: todo
position_ordinal: 8b80
title: S4 Schedule firing seam of the host, and the optional notify mail
---
From the design card 01M98GH6T7Y2SSYXH546E1SVBP. A firing with no open session goes through a host protocol that starts a new root session with the agent and the prompt, and gives back a run id and the result. Folder: a project schedule starts in its project folder; a user-layer schedule in its `folder`, by default the folder of the session where it was made; with no folder, the host makes a new empty folder for that schedule in the app container. When the optional `notify` session is open, it also gets the result as mail.

## Acceptance Criteria
- [ ] The seam is a protocol that a test host implements; no session is needed to fire.
- [ ] The folder rule and the notify mail are tested.
- [ ] Each new test is proved red, then green.

#schedule