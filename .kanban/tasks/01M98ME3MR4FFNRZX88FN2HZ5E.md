---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m98p2x1qsp18hs69dqk0z17h
  text: |-
    Research done (2026-12-07). Plan for S1:
    - New files in Sources/FoundationModelsAgents/Schedule/: ScheduleFrontmatter (+Reader, +Field), ScheduleDefinitionRules (+ScheduleFinding), ScheduleDiagnostic (+Code), ScheduleDefinition, ScheduleLayerScan, ScheduleCatalog, ScheduleCatalogBuilder. The existing AgentSchedule*/AgentScheduler files are not changed.
    - Reuse: AgentScheduleSpec.parse reads `schedule` (with now = .distantPast, so a one-time schedule that is past still loads; S3 decides ENDED). AgentScheduleSpec.parseDate reads `until`. ULID(writtenAs:) reads `notify`. AgentDefinitionRules.isValidID gives the id rule. FileCoordination.run gives the coordinated read. FrontmatterEnablement gives `enabled`. AgentDiagnostic.Severity and .Provenance are reused by ScheduleDiagnostic.
    - To not copy the typed value readers of AgentFrontmatterReader (text/list/whole number/flag + wrongTypeKeys), extract them into one internal FrontmatterValueReader that both readers use. The placeholder-name rule of AgentLayerScan (private AgentPlaceholderName) becomes an internal rule with the document name as a parameter, so `.SCHEDULE.md.<suffix>` gives the not-local skip too.
    - Only the layers with source .user or .project give schedules (AgentWriteLayer). A .defaults layer and the marketplace layers give none. Precedence as for agents: the highest layer wins, each lower copy gives a hidden-copy advisory.
    - Registry: the Generation of AgentRegistry also builds a ScheduleCatalog; AgentRegistry.scheduleCatalog() gives the cached value, like catalog(). The watcher already watches each local layer root, so a change in schedules/ reloads.
    - `schedules` becomes a reserved id (AgentDefinitionRules.reservedIDs), because `<root>/schedules/` is now a settings folder of the layer.
  timestamp: 2026-12-07T16:41:10.967061+00:00
- actor: claude-code
  id: 01m98qd7vkkgw5pybfc9p2z267
  text: |-
    Implementation landed on main (not pushed): b9ede5d refactor(definition), 7572f4f feat(schedule), 769669d docs(schedule).
    - Public API: ScheduleDefinition, ScheduleCatalog (definitions sorted by id, diagnostics, definition(named:)), ScheduleDiagnostic (+Code; Severity and Provenance are the agent types), AgentRegistry.scheduleCatalog() (cached in each build, like catalog()). ScheduleFrontmatter, the reader, the rules and the builder are internal.
    - TDD: 18 new tests in ScheduleCatalogTests (15 skip rows in one parameterized test) plus a new "schedules" row in 3 existing parameterized agent tests (settings folder, add/edit of a reserved id). All 21 seen red against a stub that built an empty catalog (and with no reserved id), then green. Full suite: 1237 tests in 143 suites passed, no warnings from the package sources.
    - Decisions the design did not state: (1) each value that does not read is a skip (also a wrong type), because a schedule fires with no person to watch it; unknown key is an advisory; enabled follows the agent rule (false = advisory, bad value = warning, loads off). (2) `schedule` is read with AgentScheduleSpec.parse and now = .distantPast, so a past one-time schedule loads; English text is a skip that says to put it in scheduleText. (3) `until` uses AgentScheduleSpec.parseDate with no clock check. (4) blank `agent` = default; else it must pass the agent id rule; it is not checked against the agent catalog. (5) `folder`: absolute path or `~` path; on a project layer it is ignored with an advisory IGNORED_FOLDER. (6) `notify` must read as a ULID. (7) only .user and .project sources give schedules; .defaults gives none. (8) placeholders .SCHEDULE.md.<suffix> give NOT_LOCAL. (9) `schedules` added to the reserved ids (agent folder scan and writer). (10) no colon retry and no decode-failure advisory: a bad YAML gives NO_FRONTMATTER.
  timestamp: 2026-12-07T17:04:18.291345+00:00
- actor: claude-code
  id: 01m98qdafp3yj5sar933fhezpw
  text: |-
    ### implement — changed
    - evidence: 3 commits (b9ede5d, 7572f4f, 769669d); new files Sources/FoundationModelsAgents/Schedule/Schedule{Definition,Catalog,CatalogBuilder,DefinitionRules,Diagnostic,Frontmatter,FrontmatterField,FrontmatterReader,LayerScan}.swift, Definition/FrontmatterValueReader.swift, Tests ScheduleCatalogTests.swift + Support/ScheduleFixture.swift; changed AgentFrontmatter(Reader), AgentDefinitionRules, ToolSpec, AgentLayerScan, AgentRegistry, 3 DocC pages, 2 existing tests. `/tmp/sah-build swift test`: 1237 passed.
    - next: /review
  timestamp: 2026-12-07T17:04:20.982502+00:00
- actor: claude-code
  id: 01m98rjhsgben6mw5fg9rtpwh4
  text: |-
    Review answers A-D done on main (not pushed): 9560ccf (C), a3df3c0 (B), d1e698b (A), cae81b2 (D), 0cc2ed6 (docs).
    - A: the wrong-type skip now names the bad value ("the value 'three' of 'count' is not a whole number"). New tests: each skip code names the file in its provenance, and its key and value in the message. Only the 3 wrong-type rows were red; the other rows and the file-skip test passed at once, because those messages already named the key and the value.
    - B: a date-only `until` says "a date needs a time, for example '2027-01-01T00:00:00Z'". The test also checks that the example loads.
    - C: the corrective for `schedules` says that 'schedules/' is the folder of the schedules of the layer. Search, read-only: there is no `schedules/AGENT.md`, no `agents/schedules/`, and no `name: schedules` in FoundationModelsAgents (without .build), FoundationModelsMarketplaces, or skills.
    - D: one decode for both formats (FrontmatterValueReader.decodedMapping with FrontmatterColonRetry). Agents retry `description` as before; schedules retry `title` and `scheduleText`, and get DECODE_NOTE. DECODE_FAILURE comes from the shared DecodeFailureLog.
    - Full suite: 1243 tests in 145 suites passed.
  timestamp: 2026-12-07T17:24:40.880197+00:00
- actor: claude-code
  id: 01m98ryngxeg5ccycz4nswjd94
  text: 'Review findings 1 and 2 of 769669d..HEAD fixed in 375a4c0 (local main, not pushed). 1: FrontmatterColonRetry.quoting(keys:in:) is pure: quotedLine(of:in:) gives each new line, with no side effect in a predicate. 2: FrontmatterColonRetry.parse(_:retryingKeys:with:) is the one parse-then-retry, generic over the parse; FrontmatterValueReader.decodedMapping and AgentFileText.topLevelMapping both call it. No behavior changes. Full suite: 1243 tests in 145 suites passed.'
  timestamp: 2026-12-07T17:31:17.917998+00:00
depends_on:
- 01M974KCEZ96XESQH2STXJB9HE
position_column: done
position_ordinal: ffb480
title: 'S1 Schedule item and file: ScheduleDefinition, SCHEDULE.md reader, rules, layer scan, catalog build'
---
From the design card 01M98GH6T7Y2SSYXH546E1SVBP. A schedule is `<layer>/schedules/<id>/SCHEDULE.md` in the user or project layer. Frontmatter: title, schedule, scheduleText, timeZone, agent (default `default`), until, count, enabled, tags, folder, machine, notify. Body: the prompt. Use the layer scan, frontmatter reader, rules and diagnostics of agents as the pattern.

## Acceptance Criteria
- [ ] A catalog of schedules is built from the merged user and project layers.
- [ ] Each field is read; a bad field gives a diagnostic, not a crash.
- [ ] Each new test is proved red, then green.

#schedule