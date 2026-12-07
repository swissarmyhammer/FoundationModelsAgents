---
assignees:
- claude-code
position_column: todo
position_ordinal: '9080'
title: 'Move to the Skills commit with folderWatcher: (id from the coordinator)'
---
From the coordinator (2026-12-07): after Skills pushes, `SkillsRegistry(…, watch: true)` becomes `folderWatcher:`. Change ReadmeExampleSource.swift:98 and SkillsToolSharingTests.swift:82. Wait for the Skills commit id from the coordinator; then pin it locally, build, full run, review, push.

## Acceptance Criteria
- [ ] Builds and the full suite passes on the new Skills commit.

#deps