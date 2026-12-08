---
assignees:
- claude-code
depends_on:
- 01M98YPQWWPD14ATYNXFCKD78F
position_column: done
position_ordinal: ffc180
title: 'enable/disable agent on a file with no frontmatter: the same as edit (adds the fences); tool texts say it'
---
Decided by the coordinator (2026-12-07). Since card 01M98YPQWW, an edit of a file with no frontmatter adds the fences and the keys. `enable agent` and `disable agent` still refuse such a file: a difference with no reason. Make them the same as the edit, with a test (red then green). State the rule in the tool text of `edit agent` and `edit schedule` (and enable/disable). Comes after the fork-hang gate test (01M992JM1N).

## Acceptance Criteria
- [ ] enable/disable agent on a file with no frontmatter add the fences and `enabled`, as edit does.
- [ ] The tool texts of edit agent and edit schedule say that an edit of a file with no frontmatter adds it.
- [ ] Test red, then green.