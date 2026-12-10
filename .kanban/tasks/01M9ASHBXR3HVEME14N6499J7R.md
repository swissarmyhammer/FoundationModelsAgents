---
assignees:
- claude-code
depends_on:
- 01M9ASB00EN8SECP55JA78QD38
position_column: doing
position_ordinal: '80'
title: 'Agents endpoint: a subscription for run changes'
---
Coordinator 2026-12-08 (D6 of 01M9ASB00E): after the work-verb fields, add a subscription of the changes of agent runs (started, state change, ended) in the shared IDChange form (`changes(after:)` family, cursor, RESYNC_REQUIRED), so a UI does not poll agentRun. Visibility as in D2. Depends on 01M9ASB00E. #surface