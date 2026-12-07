---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m98sjtbrwwgq0mkfxe2bb3mx
  text: '2026-12-07, the coordinator changed the target: Extras `main` aafd7a5 (9d67fef plus `@Operation(facts:)` and a check that a package calls itself; additions only). Registry 082a26a and Router 70db1e65 stay. Extras `main` stays additive until ACPAgent step 3. On 9d67fef: source and tests build with no change; the full suite ran. Then confirm aafd7a5 with a build and the suites that touch Extras types.'
  timestamp: 2026-12-07T17:42:18.232157+00:00
- actor: claude-code
  id: 01m98sqgjx53gjjmrjm1e1dd1c
  text: 'Correction and result: on 9d67fef the full run gave 15 issues (1243 tests). Group 1: the diagnostics page (golden, queries `{ diagnostics { … } }`, tool `list diagnostics` needs limit/cursor): fixed in this move. Group 2: conformance of the nouns agent and schedule (pages, `find`), and the article test missing find/findAgents/findSchedules: exact known problems with their cards (01M988D6A9, 01M989X53C, 01M98ACRGQ, S7). Pins now: Extras aafd7a5, registry 082a26a, Router 70db1e65.'
  timestamp: 2026-12-07T17:44:52.061574+00:00
- actor: claude-code
  id: 01m98vayatnvjbrjvjx9d1mt9r
  text: |-
    Move to Extras aafd7a5, registry 082a26a, Router 70db1e65: done on local main, not pushed. Commits: 28fc5ca, then ccdb45b.

    **Baseline.** A run on aafd7a5 before any change gave the same problems as 9d67fef. The sources built with no change. The failures were the diagnostics page, the conformance tests and the article test.

    **28fc5ca (the diagnostics page):**
    - The golden schema now has DiagnosticPage and diagnostics(first: Int = 10, after: String). It was re-recorded with GRAPHQL_GOLDEN_RECORD=1; the diff has only this change.
    - Each test query of the root diagnostics now reads items.
    - The tool `list diagnostics` takes limit (alias first) and cursor (alias after). It uses CatalogDiagnostic.page, PageRequest and Page.fitted, and the cursor is the same as the endpoint's. INVALID_PAGE_SIZE and INVALID_CURSOR are correctives.
    - Two problems came up on the way:
      - The aliases first and after were needed, because the conformance check of Extras asks for them.
      - The ParameterTextTests failed, because limit and cursor now belong to more than one operation with different texts. I added one shared guide each, in AgentsToolGuides; the limit text now also covers find agents.
    - The DocC article and the README are updated.

    **ccdb45b (known problems):**
    - The new KnownProblem.expect check gives an exact list: a new problem fails, and a listed problem that is gone fails.
    - Agent noun, card 01M988D6A98RY7VW99D93NSJSM (pages): Query.agents has no first or after and gives no AgentPage; searchAgents first is not Int = 10; list agents has no limit or cursor.
    - Agent noun, card 01M98ACRGQ6FGC7JVKCYEP93R9 (core operations): edit agent has no parameter enabled.
    - Schedule noun, card 01M988D6A98RY7VW99D93NSJSM (pages): 7 problems. Query.schedules has no first or after and gives no SchedulePage; list schedules has no limit or cursor; the aliases cursor and limit are missing.
    - Article, card 01M989X53CH8XX87Z0M4J2VTAG (find): find, findAgents and findSchedules are not named.

    **Tests.** Each new or changed test was seen red, then green:
    - the 4 new paging tests of the tool;
    - the schema test;
    - the golden schema;
    - the two fail cases of KnownProblemTests, red against a stub;
    - the parameter-texts test.

    **Builds.** The IntegrationTests build with tests passed (no warnings in our sources). The full suite passed: 1250 tests in 146 suites, with 2 known issues; both are the withKnownIssue cases of KnownProblemTests.

    **Fits no card: none.** Every open problem fits a card. On aafd7a5 no problem showed for find agents into search, remove schedule, send agent caller branch, or S7, so no known problem names S7 01M98MET7DCYTK869SWPY1YVK5 or those core items.
  timestamp: 2026-12-07T18:12:57.306080+00:00
position_column: done
position_ordinal: ffb580
title: 'Move to Extras 9d67fef, registry 082a26a, Router 70db1e65: the smallest correct move'
---
Order of the coordinator (2026-12-07): next after the push of S1, before the time-wait card and S2. SwiftPM resolves one Extras for all packages, so `main` must build and pass with Extras 9d67fef, registry 082a26a, Router 70db1e65 (local Package.resolved now: Extras 526efe9, registry f02427f, Router 32f508b).

Since 526efe9 Extras brings: pages (`ListPaging`, `PageRequest`, `Page`, `GraphQLPage`; pages of 10, `nextCursor`, `INVALID_CURSOR`, `INVALID_PAGE_SIZE`), `KeyedChangeLog`, the diagnostics page (`diagnostics(first:after:): DiagnosticPage!`), the state contract with `sync` only, `find` as the search verb, `remove` as the standard verb on both sides with an alias before each guess, `SessionDirectory.markRead` (a requirement for a conformer or fixture), `OperationDescriptor.facts`, the field marks and the gate.

Smallest correct move: it builds, the suite passes, and each new conformance problem that is real work is stated by name with its card (01M98ACRGQ core operations, 01M988D6A9 pages, 01M989X53C find, 01M989X0YA marks) as a known issue, not hidden. Review before the push. Send the commit id to the coordinator.

## Acceptance Criteria
- [ ] Build and full suite pass on the target pins.
- [ ] Each open conformance problem is named with its card.
- [ ] Review clean; pushed.

#deps