---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m98yqp303dawed00h75c528n
  text: '2026-12-07, the coordinator: Skills loses comments too (SkillFileText.changed rebuilds with Yams). So the line edit goes into Extras as the one implementation, with the schedule writer of S2 as the base. This card WAITS for the Extras id; then the schedule writer and the agent writer both move to the Extras form. No second copy here.'
  timestamp: 2026-12-07T19:12:20.576993+00:00
- actor: claude-code
  id: 01m990x0mpf9vvxm2fvbmazbb3
  text: |-
    2026-12-07, Extras main e806ba2 has the ONE frontmatter line edit (additions only): `FrontmatterValue` (.scalar, .text, .list, .boolean, .integer), `FrontmatterChange` (.set(key, value), .remove(key)), `FrontmatterLineEdit.edited(_ fileText:, changes:, body:) throws(FrontmatterEditError) -> String`, `FrontmatterEditError` (flowMapping, notParsable, checkFailed(key:); nestedKey goes away in a later small commit: a change names a top-level key only). Each edit is parsed again and accepted only when each other pair is as it was; no silent rebuild.
    Schedule writer move: ScheduleFileText.make/changed → FrontmatterLineEdit.edited(text, changes:, body: prompt) (make passes ""); ScheduleKeyChange(key, value: nil) → .remove(key); text(_:) → .scalar, list(_:) → .list, flag(_:) → .boolean, count → .integer.
    Expected test changes: texts plain where safe; a NEW tags list is block; a flow-mapping frontmatter throws .flowMapping (tell the caller in words, no rebuild); a text that parses only after FrontmatterColonRetry gets notParsable: the edit refuses with a corrective that names the line (a person must correct the file). Tests: flowMappingIsWrittenAgain, changeKeepsOtherLines, newKeyGoesLast, changedListKeepsInnerComments.
    Then `edit agent` uses the same edit, with the test "an edit of one key leaves each other byte as it was". Place: after S3 (needs a pin move to Extras e806ba2).
  timestamp: 2026-12-07T19:50:12.374588+00:00
- actor: claude-code
  id: 01m992we1k2at62sjh7n5z3b5g
  text: '2026-12-07: the Extras move of this card goes to Extras main 1446b55 (or later): it has the line edit with `nestedKey` gone. Same move, one small commit: Extras 1446b55 has `GraphQLEndpoint.storedResponseCount(ofSubscription:variables:operationName:) async -> Int?` (requirement, default nil). The conformance check reads it when the subscription started: 0 ends the wait at once with "<subject> gave no response."; a stored response wins at once with no clock advance. Give the count in the agents endpoint (the change log knows the stored entries after the cursor), so that AgentsGraphTests.theEndpointConforms no longer needs the manual clock that never advances (78a09b4).'
  timestamp: 2026-12-07T20:24:50.483919+00:00
- actor: claude-code
  id: 01m995zjy8egjgv3bnaw7rzf19
  text: '2026-12-07 implement: pin moved to Extras 1446b55275facd38475f6ad1dc14bc56ae4ad4d1 (Package.resolved and IntegrationTests/Package.resolved, foundationmodelsextras only; resolve ok, build ok, no other pin needed). Conformance problems unchanged at the new pin (Catalog conformance + Agents graph + Known problem suites green, 2 known issues = KnownProblemTests by design). Findings: (1) Extras FrontmatterChange.key is internal, thus ScheduleKeyChange stays as (key, FrontmatterValue?) with a `change` mapping. (2) Extras edited(body:) on a text with no frontmatter puts the body first, so make() runs the keys first and the body second (a body that starts with `---` stays the body). (3) ChangeLog has no public count of entries after a cursor; the count is made by reading changes(after:) up to the newest cursor. (4) AgentsToolEnableTests.aFindingDoesNotStopTheSwitch had a colon-retry argument ("description: Deploy: run the tests"); by the card decision that file is now refused, so the argument moves to a new refusal test.'
  timestamp: 2026-12-07T21:18:59.528623+00:00
- actor: claude-code
  id: 01m997n911sn7wyxc61eyckj0h
  text: |-
    ### implement — changed
    - Extras pin: 1446b55275facd38475f6ad1dc14bc56ae4ad4d1 (both Package.resolved files; no other pin moved; Package.swift unchanged).
    - Commits (local, not pushed): 278628b refactor(schedule) the schedule writer uses the one frontmatter line edit of Extras; 588e33e fix(agents) edit agent keeps each comment of the frontmatter; 83f80c4 feat(graph) the agents endpoint states the stored responses of a subscription (manual clock gone from theEndpointConforms).
    - Red then green: ScheduleFileTextTests (changeKeepsOtherLines, endOfLineCommentStays, newKeyGoesLast, changedListKeepsInnerComments, flowMappingIsRefused [was flowMappingIsWrittenAgain], listFrontmatterIsRefused [was listFrontmatterGivesNil], makeWritesKeysInOrder, makeKeepsFencedPromptAsBody [new; red came from the quote form]); ScheduleWriterTests (addNormalizesSchedule, editKeepsOtherLines, editOfFlowMappingIsRefused [new], editOfColonRetryTextIsRefused [new]); AgentsToolWriteTests.editOfOneKeyKeepsEachOtherByte [new, "an edit of one key leaves each other byte of the file as it was"]; AgentsToolEnableTests.aColonRetryFileIsRefused [new; the colon-retry argument left aFindingDoesNotStopTheSwitch]; AgentsGraphTests aCursorBeforeOneChangeStatesOneStoredResponse, noCursorStatesNoStoredResponse(x2), aCursorOfAnotherRunStatesOneStoredResponse [new].
    - Full run: 1352 tests in 152 suites passed, 2 known issues (KnownProblemTests by design), no warnings. IntegrationTests build --build-tests: Build complete.
    - Conformance known-problem list: no change at the new pin.
    - Open point for the coordinator: Extras ends the wait at once only for a count of 0. For a count of 1 or more (and for nil, e.g. the broken document "{"), the read still races a 10 s sleep on the real clock (ContinuousRunClock, the default now that the test gives no clock). The stored response wins at once in practice, but the race of 78a09b4 is not fully gone.
    - next: /review
  timestamp: 2026-12-07T21:48:18.849977+00:00
- actor: claude-code
  id: 01m997t1tbrss6f4g1n18sct2d
  text: |-
    ### implement — changed
    - Coordinator change: theEndpointConforms gives ManualRunClock() again, together with storedResponseCount (count 0 ends at once; count >= 1 races only the manual clock, which never wins). No real clock in the test.
    - evidence: commit a417a3a (test only); `/tmp/sah-build swift test --filter AgentsGraphTests`: 22 tests in 1 suite passed, no warnings.
    - The Extras point (read a stored response with no sleep when the count is > 0) goes to the coordinator.
    - next: /review
  timestamp: 2026-12-07T21:50:55.307555+00:00
- actor: claude-code
  id: 01m9981tf37pfympv6npr5wrdr
  text: |-
    ### implement — changed
    - Review finding fixed: "Registry/AgentFileText.swift:76 `AgentFileText.make` repeats the two-step create of `ScheduleFileText.make`". New Definition/FrontmatterFile.swift `FrontmatterFile.make(changes:body:)`; AgentFileText.make and ScheduleFileText.make both call it. No behavior change.
    - evidence: commit 32db67f; `/tmp/sah-build swift test --filter "ScheduleFileText|ScheduleWriter|AgentsToolWrite|AgentsToolEnable"`: 109 tests in 4 suites passed, no warnings.
    - next: /review
  timestamp: 2026-12-07T21:55:09.923989+00:00
position_column: done
position_ordinal: ffba80
title: 'edit agent keeps each comment of the frontmatter: one shared line edit with the schedule writer'
---
Decided by the coordinator (2026-12-07). Today an `edit agent` loses each comment of the frontmatter: AgentFileText rebuilds the frontmatter with Yams. That is a loss of what the person wrote. The schedule writer (S2, ScheduleFileText) changes only the lines of the changed keys.

Work: the agent writer gets the same line edit, with ONE shared implementation (not a second copy). A test shows that an edit of one key leaves each other byte of the file as it was.

WAIT before the agent part: the coordinator asks Skills and Rules if their writers lose comments too. If they do, the line edit goes into Extras, and the coordinator says so before this card is built.

## Acceptance Criteria
- [x] One line-edit implementation serves the agent writer and the schedule writer (or Extras, if the coordinator says so).
- [x] A test: an edit of one key leaves each other byte of the file unchanged.
- [x] Each new test red, then green.

#bug