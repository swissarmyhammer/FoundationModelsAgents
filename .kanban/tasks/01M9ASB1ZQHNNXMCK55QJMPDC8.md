---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bk5tys728krew64q0zjnh8
  text: '2026-12-08: BRANCH step3-exposure is PUSHED (3d4fdac the marks, d0ae452 the docs), based on 018d30b with the registry at 7dcd617. The full remote run passed 1550 tests. The agents model view: search, start, check, cancel, send, send caller. The schedules model view is empty. The tests call OperationTool.perform (188 moved, 0 deleted). The description is the model operations plus toolGuidance(). It WAITS for the coordinator''s release (ACPAgent mounts graphql). Open: (a) the answer texts of GraphQL-only ops name tool ops (a follow-up card after the release; the user''s text); (b) the Extras Trash.searchCorrective names list agents (sent to Extras). The worktree is removed.'
  timestamp: 2026-12-08T19:48:04.697585+00:00
- actor: claude-code
  id: 01m9bmesa9tggn4cta7swjrse5
  text: '2026-12-08, Extras main 9d43aea adds `Trash.searchCorrective(group:)`: "The Trash is a list: use list(filter: \"is:trashed\") in the group `agents`, through the `graphql` tool." The old `searchCorrective(nouns:)` stays, so this is not a break. On the exposure branch step3-exposure, call the `group:` form for agents and schedules, at an Extras pin >= 9d43aea, before the release merges it. It is the model-correction part of the two-part error design (01M9BK6M6P).'
  timestamp: 2026-12-08T20:10:26.505896+00:00
position_column: doing
position_ordinal: '8680'
title: 'Step 3: each operation of the agents and schedules tools states `exposure:`'
---
Tool plan step 3 (HELD until the coordinator releases it; needs the Extras step-1 id with `@Operation(…, exposure:)`). agents: .both for search/start/check/send/cancel/send caller; .graphQL for list, show, list diagnostics, add, edit, enable, disable, tag, untag, trash, restore, empty trash. schedules: .graphQL for all 14. Pin move of Extras with it. Parent: 01M9AS4XQC. #surface