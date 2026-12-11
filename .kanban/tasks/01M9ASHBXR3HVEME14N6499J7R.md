---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9grf77k4spw6mvh0s00fxyc
  text: Picked up the half-done work. Moved it from branch `wip/run-changes` (80d4a88 + uncommitted changes) to the working tree of `main` (749c3b1) as uncommitted changes. `git diff main` before and after is byte-identical. The branch `wip/run-changes` is not changed.
  timestamp: 2026-12-10T19:56:47.219517+00:00
- actor: claude-code
  id: 01m9gszsnd76y2rbhex5xt3mrj
  text: |-
    ### implement — changed
    - evidence: uncommitted on main (base 749c3b1). New GraphQL fields: `Subscription.runChanges(after: String): AgentChange!` (group feed `agentsRunChanges`) and `Query.runCursor: String!` (group extra field `runCursor`, field mark `check agent`). Schema version 4. Red proof: with `feed?.record` turned off, all tests of RunChangesTests failed at once with an empty list of changes (no hang). Green: `swift test` (remote), "Test run with 1668 tests in 197 suites passed after 90.181 seconds with 2 known issues". The group check, the field marks, the schema-only group equality and the golden are in that run.
    - corrected in the work that was left: (1) `runChanges` had its own filter stream with a Task and no bound on its buffer; it now uses `ChangeLog.changes(after:where:)`, thus a slow subscriber gets RESYNC_REQUIRED. (2) `RunChangeHub` kept the id of each run for the life of the runner; `AgentRun.publishChange` now gives `isStart` from `publishedStatus`. The test that drove the hub directly for that set is removed; "the start of a run gives its id in added..." checks the same sequence with a real run. (3) The doc key of `AgentRunVisibility.sees(caller:)` now names the internal parameter. (4) Two old expectations followed the change: the extra field `runCursor` (AgentsGroupTests) and version 4 (AgentsToolEndpointTests).
    - note: a run whose setup failed gives one change only, `added`; the run is then already FAILED.
    - next: review (the card stays in doing). Do not commit the branch wip/run-changes; its content is now in the working tree of main.
  timestamp: 2026-12-10T20:23:18.957478+00:00
- actor: claude-code
  id: 01m9gtpa03s1qxtkwrx4cnaan5
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (commit ff3236a): 0 findings, 0 confirmed, 1 refuted; 7 review tasks attempted, 0 failed. 15 files reviewed. 9 files not reviewed: 6 under `.kanban/` (.reviewignore); README.md, DelegatingWithTheAgentsTool.md and Tests/Fixtures/agents.graphql (no validator matches).
    - next: none; the card is in done.
  timestamp: 2026-12-10T20:35:36.579221+00:00
- actor: claude-code
  id: 01m9gtpkskqs4a9eqjkred0zxr
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — runChanges(after:) subscription and runCursor query, schema version 4
    - test: green — swift test, 1668 passed (2 known issues); root and IntegrationTests builds
    - commit: ff3236a
    - review: clean — 0 findings, 15 files
  timestamp: 2026-12-10T20:35:46.611943+00:00
depends_on:
- 01M9ASB00EN8SECP55JA78QD38
position_column: done
position_ordinal: fff180
title: 'Agents endpoint: a subscription for run changes'
---
Coordinator 2026-12-08 (D6 of 01M9ASB00E): after the work-verb fields, add a subscription of the changes of agent runs (started, state change, ended) in the shared IDChange form (`changes(after:)` family, cursor, RESYNC_REQUIRED), so a UI does not poll agentRun. Visibility as in D2. Depends on 01M9ASB00E. #surface