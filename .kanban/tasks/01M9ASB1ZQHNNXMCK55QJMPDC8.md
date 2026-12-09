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
- actor: claude-code
  id: 01m9d6trfbxw0pb9f6smdyrkrp
  text: '2026-12-09 rebase of step3-exposure onto main 0fa2fff (local, not pushed yet). Conflicts: SchedulesGraph (kept main derivedFieldMarks), AgentsTool+Ops and AgentsToolText (useTheSchedulesTool renamed onASchedule, now TwoPartText: message "Schedules aren’t managed with agents.", correction = Extras graphQLOnlyOperation text in group schedules; disabledAgent keeps main''s GroupCorrection update(input:{id,enabled:true}) correction, branch enableField dropped), AgentsToolOperations (facts + exposure together), tests (toolAnswer of two-part errors through perform). New commit: search of the Trash gives INVALID_QUERY with Trash.searchMessage and Trash.searchCorrective(group:) (agents/schedules tools; endpoint searchAgents unchanged, still registry text). Field marks of both groups read the field view (filter includesGraphQL); new test each marked op is in the field view (red by mutation: send agent .tool). OperationDescribing.operationDescriptor(for:) follows Extras: resolves through the model view, a GraphQL-only op gives nil.'
  timestamp: 2026-12-09T10:50:47.659169+00:00
- actor: claude-code
  id: 01m9d9hmq1d6defdsgkg00dxat
  text: |-
    ### implement — changed
    - evidence: step3-exposure PUSHED at 05e0021 on main 0fa2fff (c9cf474 exposure, 8787bd1 search Trash group correction + field-view marks, 84988ad docs, d0292e3 docs of the two texts, 05e0021 tests of main moved to perform + lookup follows Extras model view). Full remote run: 1648 tests in 186 suites passed, 2 known issues (KnownProblem self-tests), no new warnings. Known-problem lists unchanged (old check and group check green with the same exact lists).
    - open: searchAgents of the endpoint still gives the registry text "use list agents with is:trashed" as its message; the answer texts of GraphQL-only ops name tool ops (follow-up (a)).
    - next: coordinator merge.
  timestamp: 2026-12-09T11:38:14.625318+00:00
position_column: done
position_ordinal: ffe380
title: 'Step 3: each operation of the agents and schedules tools states `exposure:`'
---
Tool plan step 3 (HELD until the coordinator releases it; needs the Extras step-1 id with `@Operation(…, exposure:)`). agents: .both for search/start/check/send/cancel/send caller; .graphQL for list, show, list diagnostics, add, edit, enable, disable, tag, untag, trash, restore, empty trash. schedules: .graphQL for all 14. Pin move of Extras with it. Parent: 01M9AS4XQC. #surface