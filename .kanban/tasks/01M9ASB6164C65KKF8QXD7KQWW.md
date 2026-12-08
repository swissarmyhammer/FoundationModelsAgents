---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9av7cj7g5sat35dzev5k4r9
  text: '2026-12-08, Extras checked our goldens against the unified namespace. Step-3 rows: (1) agents `emptyTrash(input: EmptyTrashAgentsInput!)`; (2) schedules `emptyTrash(input: EmptyTrashSchedulesInput!)`. The required `!` part comes first in 01M9AP71EV, by the coordinator''s order; the type rename waits for step 3. (3) `searchAgents` and `searchSchedules` get `filter`. These stay as they are: enable as `update<Noun>(input:{enabled})`, and `startSchedule` as a non-standard field of the group. The work verbs are fields of the agents group; send caller is tool only.'
  timestamp: 2026-12-08T12:49:29.671458+00:00
- actor: claude-code
  id: 01m9ayq2sp93wa2sck3550e6e0
  text: '2026-12-08, Extras main 1f5ad41: the verb families start=run=use and read=fetch=open are now ONE shared table in Extras. At step 3, drop `"start": ["run"]` from `AgentsAliases.showAndStartVerbs` (and `runAgent` -> startAgent in the new `AgentsAliases.run` of the work-verbs commit 1f1a707, if it repeats the family), because the group check names a package that repeats a family.'
  timestamp: 2026-12-08T13:50:29.686612+00:00
- actor: claude-code
  id: 01m9ayvth3j5hpygnynggkw343
  text: '2026-12-08, coordinator: the otherMachine and unassigned move hints (today "call edit schedule … machine: "this"" in the tool line) become endpoint form at step 3 (`update(input: { id, machine: "this" })` in the schedules group). They go where the generated group guidance reads them. Ask Extras where `toolGuidance` takes it from. No hint goes into a field that a UI shows.'
  timestamp: 2026-12-08T13:53:05.059234+00:00
- actor: claude-code
  id: 01m9ayw9qtdez7xa0egkqxtmvr
  text: '2026-12-08, Extras answer: put the move hint in the SDL DESCRIPTION of `UpdateScheduleInput.machine`, for example "To move a schedule of another Mac to this Mac, give `this`." A model reads descriptions through introspection, and a UI does not show them. The generated toolGuidance is only from the table, and GraphQLCatalogGroup has no per-group guidance string. The GraphQLTestKit description check makes each field describe itself. This can be done before step 3 too: it is a description change only.'
  timestamp: 2026-12-08T13:53:20.634110+00:00
- actor: claude-code
  id: 01m9az89rmj96gyt9pyfzvdm8v
  text: '2026-12-08, the coordinator RELEASED one part of step 3, after the S7 push and the pin move: "give the groups" `agents` and `schedules` as an ADDITIVE change, WITHOUT the EmptyTrash rename. Extras origin/main b801a92 has GraphQLCatalogGroup, GraphQLCatalogGroupProviding, with(endpoint:), the standard `cursor`, NamePosition.groupField and the verb families, so drop our own "start": ["run"]. The pilot to follow is Marketplaces 8c23274. Our own fields (startSchedule, the work verbs) keep their names. The feeds are `agentsChanged` and `schedulesChanged`. The endpoint, the tools and the goldens stay. Send Extras and the coordinator each thing that does not fit. The pin move must take Extras >= b801a92. The other step 3 tasks stay HELD.'
  timestamp: 2026-12-08T13:59:53.876218+00:00
- actor: claude-code
  id: 01m9b2qw850ajf54arpdev396v
  text: |-
    2026-12-08, STEP 3 FIRST HALF RELEASED (/tmp/sah-shared/STEP3-first-half.md). After the two merges, on main, with Extras >= cd1567f:
    (1) the groups `agents` and `schedules` (GraphQLCatalogGroupProviding, form .catalog, so `<group>Changed` and `cursor` always exist; the example is Marketplaces 8c23274). enable and disable go through update(input:{id, enabled}). A mutation that takes nothing has no argument.
    (2) The catalog test ALSO runs GraphQLCatalogGroupConformance.problems(group:tool:noun:columns:exceptions:operations:hostMakesKey:), beside the old check until step 4.
    (3) The standard `search` uses the registry's searchPage once the registry sends its id. Page.init is public (Extras c92d66f).
    (4) RENAME EmptyTrashInput to EmptyTrashAgentsInput and EmptyTrashSchedulesInput. This is a break: at the merge, send the id to testudoapp-a4 and to the view kit (agentviewkit-0b).
    (5) Marks from the field view, only if nothing changes for a model today.
    SECOND HALF on a BRANCH (push the branch and wait for release): `exposure:` on each operation (all schedules `.graphQL`; an empty model view is legal, Extras 3161337 hasModelOperations), and a mark that hides an operation. Send each main id and branch id to the coordinator, and each misfit to Extras.
  timestamp: 2026-12-08T15:00:50.053672+00:00
- actor: claude-code
  id: 01m9b9bhvk5esrjs4qfr1pz058
  text: '2026-12-08, registry main d13c18c, for point 3 (the standard search): e747f4b `searchPage(query:filter:first:after:list:snippet:visible:canSeeTarget:) -> Page<SearchHit<Item>>` is THE one form of the standard `search` field of each noun. Use page.map(\.item) for a Page<Item>. It takes first/after, `list: PageList` is required, and a bad cursor throws SearchCursorMismatch (INVALID_CURSOR). It needs Extras >= c92d66f. Breaking: c4c2a82 removes search(intent:limit:), Match, Match.score and Match.signals. A git grep finds no use of them here, only our own ModelMatch and ToolMatch. Also: SearchHit.matchedKeys, SearchPage.total, and `list:` on search/searchGroups. Take the registry pin move in the step-3 work.'
  timestamp: 2026-12-08T16:56:26.227529+00:00
- actor: claude-code
  id: 01m9ba3afv1ja9m2p49k84scrt
  text: '2026-12-08, the registry (unified app search, accepted by the coordinator), PART 2, WITH point 3: the standard `search` page of the agents and schedules groups also gives `rows: [SearchRow!]!` (one row for each item, in the same order) and `total: Int!`, from the registry helper `SearchHit.row(noun:)` and the page total. SearchRow { id, noun, title, snippet, matchedKeys } is ONE shared type from Extras (part 1), so the composer can merge it. Multitool''s root `search` calls each group''s search. WAIT for the registry and Extras ids.'
  timestamp: 2026-12-08T17:09:25.115709+00:00
- actor: claude-code
  id: 01m9bahc16g921rsc6aaa4vrwv
  text: '2026-12-08, Extras'' final naming rule inside a group (part 4, main 9f6710a). A non-standard field whose noun is the group''s noun drops the noun in the one schema when the rest is a verb of the noun table: schedules { startSchedule } becomes schedules { start }, and agents { startAgent, sendAgent, cancelAgent, agentRun/check } becomes agents { start, send, cancel, check }. send caller is tool only. The ENDPOINT names do not change, because the group delegates by a map, and the old name stays an alias with a warning. At the pin after Extras card ^z9vrm1n lands, the group DECLARES each extra field as (packageField, verb, noun), for example ("startSchedule", "start", "schedule"). Extras sends the id.'
  timestamp: 2026-12-08T17:17:05.446461+00:00
- actor: claude-code
  id: 01m9be6dpb3cbyz0xc5s5ex3zy
  text: '2026-12-08, Extras main 99f06b8, the golden window. Take it at the next Extras pin, in the same commit as the goldens: (1) the op choices show the short form for the tool''s own noun (send, start), and send caller keeps its noun; the op field text is new; adjust AgentsToolSchemaTests.theSchemaHoldsEachOperation and theMessagingSchemaHoldsOnlyTheMessageOps. (2) `total: Int` (nullable) on each page type, including the hand-built ones (AgentsGraphPage, AgentsGraphSearch, SchedulesGraphSchema ~381). (3) ExtraField(root:packageField:verb:noun:) declarations for startSchedule and the agent work verbs. Sent to the step-3 lane.'
  timestamp: 2026-12-08T18:21:01.003807+00:00
- actor: claude-code
  id: 01m9bfv1xd87g80jgcsemdk95n
  text: '2026-12-08, Extras main 376065e: waitForSleepers ends at a cancel (82770b4), which closes the review finding of 01M9B1SM3G at this pin, and GraphQLCatalogGroup.owner = "FoundationModelsAgents" for both groups. Sent to the step-3 lane.'
  timestamp: 2026-12-08T18:49:45.645798+00:00
- actor: claude-code
  id: 01m9bhd07fyee409ryg67rexw6
  text: '2026-12-08, FIRST HALF PUSHED: a79ba27 (the rename and the golden window), 8140949 (the groups, with ExtraField), 018d30b (the group check, filter on both searches, run dropped from the noun tables). origin/main is 018d30b, on Extras 376065e and registry 7dcd617. The full run passed 1536 tests, IntegrationTests builds, and the review has 0 findings. The ids went to testudoapp-a4, agentviewkit-0b, ACPAgent (SchedulesTool.make graph:) and the coordinator. Misfits went to Extras (totalText is internal; no one-field or one-argument exception; the old and group checks conflict on filter). OPEN: point 5 (rows and total) waits for the registry''s SearchHit.row(noun:); point 6 is skipped (no marks today). NEXT: the exposure half on a branch.'
  timestamp: 2026-12-08T19:17:02.319734+00:00
- actor: claude-code
  id: 01m9bja7qsz7a30ptmajtmzsda
  text: '2026-12-08, Extras: the page texts are public (GraphQLPage.itemsText, nextCursorText, unknownKeysText, totalText, totalType; the commit after 5be1a06). At the next Extras pin, the four hand-built pages (AgentsGraphPage, AgentsGraphSearch, AgentRunPage, SchedulesGraphSchema) read them and copy nothing. Extras recommends `filter` on the TOOL''s search agents and search schedules too. That waits: by the coordinator''s hold rule a tool-side requirement is not built (known problems of the step-5 card) unless the coordinator changes the rule for parameters.'
  timestamp: 2026-12-08T19:33:00.281402+00:00
- actor: claude-code
  id: 01m9bm2cmpjwjm27x1ncxsnhgg
  text: '2026-12-08, registry main 1acf5ae (which includes the revert 0dc87ee) has `SearchHit.row(noun:) -> SearchRow`. Point 5 is now buildable: the standard search uses `searchPage`, then `rows: page.items.map { $0.row(noun: "agents") }` (and "schedules") and `total: page.total`. Title = the `name` key (the agent''s display name; for a schedule, its title or id), else the first non-blank line of the block, else the id. Snippet = the snippet text; matched keys = the hit''s. It needs Extras >= 376065e (our pin). Do it with the registry pin move to 1acf5ae, after the ACPAgent schedule card commits; that pin also closes 01M9BHCXHK.'
  timestamp: 2026-12-08T20:03:40.310547+00:00
- actor: claude-code
  id: 01m9bn51wbg6qc2h8x41jqqv1y
  text: '2026-12-08, registry search audit (read only, at b028b59), with four misfits: (1) searchAgents and searchSchedules build their pages by hand from searcher.search; use searchPage. (2) AgentSearchError wraps SearchQueryError and hard-codes INVALID_QUERY/INVALID_CURSOR (AgentSearch.swift:290, 293, 377); let SearchQueryError pass through and use PageError.invalidCursor. (3) Our own Trash check (AgentsPaging.namesTrash, AgentSearch.swift:380); the registry refuses it with one corrective when the searcher has nouns:. (4) The blankQueryError of searchSchedules (SchedulesGraphSchema.swift:156); the registry gives INVALID_QUERY .empty. FITS: a stable order and total; rows come with registry 1acf5ae. All four were sent to the pin/point-5 lane.'
  timestamp: 2026-12-08T20:22:36.171618+00:00
- actor: claude-code
  id: 01m9bq6e9qpj0dxa17b615eqr7
  text: '2026-12-08, POINT 5 PUSHED: 8735b5e (searchAgents and searchSchedules use the registry''s searchPage; AgentSearchPage and ScheduleSearchPage give rows: [SearchRow!]! from SearchHit.row(noun:); total stays Int nullable, as the Extras contract requires), c3f6110 (the audit points 2-4: the refusals are the registry''s and Extras'' errors, with the same codes), ece59df (review: one refusal helper). Pins: registry af52c8f, FolderWatch 564c0b9. Visible changes: a blank `after` gives INVALID_CURSOR; the search error texts are now the registry''s and Extras''; a plain not:trashed in a search is not refused. Extras'' addUnifiedSearchTypes adds SearchRow, SearchSection, SectionError and SearchResult to each schema. The page texts of Extras are still internal at 376065e, so the copy stays until an Extras pin moves. Point 6 is skipped.'
  timestamp: 2026-12-08T20:58:18.807585+00:00
- actor: claude-code
  id: 01m9bxa1kjmxqhn95x8ep318bc
  text: '2026-12-08, coordinator decision (registry 9447702, Extras doc): SearchRow.noun is the SINGULAR noun of the tool''s noun table, so the rows use row(noun: "agent") and "schedule", read from the noun table. 8735b5e used the plurals; the fix is sent to the pin lane as its own commit.'
  timestamp: 2026-12-08T22:45:08.338829+00:00
position_column: doing
position_ordinal: '8580'
title: 'Step 3: the `agents` and `schedules` groups (GraphQLCatalogGroup) with the standard names'
---
Tool plan step 3 (HELD; needs Extras step-1 GraphQLCatalogGroup id). Give `agents` and `schedules` as groups: static SDL, scope sessionFolder, standard name map (list, show, search, diagnostics, add, update, enable, disable, trash, restore, emptyTrash) from the noun tables; the work verbs and the schedule's own fields beside them. Rename `EmptyTrashInput` to `EmptyTrashAgentsInput` / `EmptyTrashSchedulesInput`. New goldens only at the coordinator's go. Parent: 01M9AS4XQC. #surface