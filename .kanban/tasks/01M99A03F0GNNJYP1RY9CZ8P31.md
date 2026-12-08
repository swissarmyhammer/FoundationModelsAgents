---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m99a65gw2d39de7g1cdscn0p
  text: '2026-12-07, picked up. Pins (both Package.resolved files, root and IntegrationTests; note both are git-ignored, so the pin change is local and has no commit): Extras 1446b552 → 176812860aa30c7beff2ada1342a90d17334af50 (origin/main, contains 1768128), Router 70db1e65 → 3df8ee378fb7c0b40a52d516d1996862ecdcc22b (origin/main, contains da6a96f0). `swift package resolve` for both packages: resolved, no other pin moved. Gate test host folder now holds `session-tag` and `session-agent.json` (no index.md).'
  timestamp: 2026-12-07T22:32:29.468711+00:00
- actor: claude-code
  id: 01m99cpk3n38v0ydf7wydg5x75
  text: '2026-12-07: Extras pin moved again, to 31b392bcc1933956d2d5f1d6824614d5c1429117 (origin/main; has 5e3ca01 list identity of cursors and 0931d31 the shared diagnostics table), both Package.resolved files, `swift package resolve` both: only Extras moved. The `show <noun>` with no id change is NOT in Extras main yet (31b392b), so AgentsAliasesTests.showWithTheSingularNeedsAnID stays as it is. Removed the local `first`/`after` aliases of `list diagnostics` (AgentsToolOperations.swift, ListDiagnostics): the shared table NounAliasTable.diagnostics gives them now. Agents uses only CatalogDiagnostic.page (default list `diagnostics`) and no ListPaging.page/PageCursor directly, so no list: argument to add. The first full run on Extras 1768128 never ran (it waited 30 minutes for a build slot; I ended my own queued process); the full run is now on 31b392b + Router 3df8ee37.'
  timestamp: 2026-12-07T23:16:24.821085+00:00
- actor: claude-code
  id: 01m99d19214gqntw4715x6fdqv
  text: '2026-12-07: Extras main 31b392b (with 0931d31, the list identity) cannot be taken: the Skills pin 416f233 (and Skills main 4cdfb73) calls ListPaging.page with no `list:` (SkillsGraphResources.swift:141, Resources/ListResource.swift:146). This card takes Extras 1768128 (ignored keys, before 0931d31) and Router 3df8ee37 (contains da6a96f0). The list identity (local first/after aliases of list diagnostics go; PageList) is a follow-up after Skills pushes `list:`. `show <noun>` with no id: not in Extras main yet.'
  timestamp: 2026-12-07T23:22:14.977560+00:00
- actor: claude-code
  id: 01m99h17jfgasd41vhwxdmkk6r
  text: |-
    2026-12-07: BLOCKER for item 3 (list identity): Extras ≥ 5e3ca01 (in 31b392b) does not build with the Skills pin 416f233, and Skills origin/main 4cdfb73 has the same old call: "missing argument for parameter 'list' in call" (ListPaging.page) at FoundationModelsSkills SkillsGraphResources.swift:141 and Resources/ListResource.swift:146. A Skills pin would have to move, and Skills main has no fix yet → reported to the coordinator. The pin is back on Extras 1768128 (which lacks 5e3ca01) + Router 3df8ee37; the local first/after alias removal waits for 0931d31.
    Full run on 1768128 + 3df8ee37 (after one hour in the slot queue): 1357 tests, 23 issues + 2 known; all 23 are the ignored-key notes in text answers (check agent, send agent, cancel agent with an extra key; remove agent with `content`; list agents / find agents with `name` and `agent`). Catalog conformance passed: NO new conformance problem (no bare-array answer among the Agents operations). Fixes: a test support `IgnoredKeys` (the sentence of Extras IgnoredKeysNote, which is internal there) and the expected answers of AgentsAliasesTests, AgentsToolShowTests, AgentsToolOperationsTests, AgentsToolWriteTests.
  timestamp: 2026-12-08T00:32:07.759552+00:00
- actor: claude-code
  id: 01m99p92e3pfa12d0cb3016q29
  text: |-
    ### implement — changed
    - pins (local, both Package.resolved files are git-ignored): Extras 176812860aa30c7beff2ada1342a90d17334af50, Router 3df8ee378fb7c0b40a52d516d1996862ecdcc22b; no other pin moved. Scope by the coordinator: the list identity, Skills b15b1ab and the registry Trash default go in card 01M99ECGYB, not here.
    - commits (local, not pushed): 338e87e (test support IgnoredKeys + the 23 ignored-key expectations in AgentsAliasesTests, AgentsToolShowTests, AgentsToolOperationsTests, AgentsToolWriteTests), a6a9358 (host folder of the fork gate test holds session-tag and session-agent.json).
    - evidence: changed suites 129 tests passed; full suite `/tmp/sah-build swift test`: 1357 tests in 152 suites passed, 2 known issues, 0 failures (1 build-system warning `missing creator for mutated node` of mlx-swift_Cmlx.bundle, not from this change); IntegrationTests `swift build --build-tests`: Build complete. Gate test `hostFolderOfAForkDoesNotHideItsChain`: green on Router 3df8ee37, RED on Router 48d6c00d (throwaway APFS clone, Extras 1446b552): only `summary?.kind == .fork` fails.
    - conformance: no new problem (catalog conformance passed on 1768128; no bare-array answer in Agents); known-problem list unchanged.
    - next: card stays in doing for review.
  timestamp: 2026-12-08T02:03:47.523556+00:00
position_column: done
position_ordinal: ffbc80
title: Move to Extras main 1768128 (ignored keys) and Router da6a96f0+ (fork lookup fix)
---
From the coordinator (2026-12-07).
1. Extras main 1768128 merged the ignored keys (user decision): a tool operation runs with the parameters it knows and NAMES each unknown key in its answer (an object answer gets a top-level key `ignored`; a text answer gets a new line; an array answer stays). Run the full suite on it; correct each test that sends an unknown key and compares the whole answer; and the new catalog problem for an operation that answers a bare array (it must answer a page object): fix it if it is ours now, or name it with its card (pages 01M988D6A9) in the known-problem list.
2. Router to da6a96f0 or later (it fixes the lookup defect of 6fc7f396). Keep `RestoreEndToEndTests.hostFolderOfAForkDoesNotHideItsChain` on main. Add the ACPAgent fact to its host folder: at the start of EACH session (a fork too) the host writes `<root>/<id>/session-tag` and `session-agent.json`, with no `index.md`; the test's host folder holds those two files.
3. The list identity of the pages merges next in Extras; the coordinator sends its lines (not this card).
Only the Extras and Router revisions change in Package.resolved (both files); if another pin must move, report it.

## Acceptance Criteria
- [ ] Builds and the full suite passes on Extras 1768128+ and Router da6a96f0+.
- [ ] The fork gate test's host folder has session-tag and session-agent.json.
- [ ] Each new conformance problem is fixed or named with its card.

#deps