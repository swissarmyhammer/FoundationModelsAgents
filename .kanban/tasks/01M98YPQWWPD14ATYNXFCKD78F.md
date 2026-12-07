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
position_column: todo
position_ordinal: '9180'
title: 'edit agent keeps each comment of the frontmatter: one shared line edit with the schedule writer'
---
Decided by the coordinator (2026-12-07). Today an `edit agent` loses each comment of the frontmatter: AgentFileText rebuilds the frontmatter with Yams. That is a loss of what the person wrote. The schedule writer (S2, ScheduleFileText) changes only the lines of the changed keys.

Work: the agent writer gets the same line edit, with ONE shared implementation (not a second copy). A test shows that an edit of one key leaves each other byte of the file as it was.

WAIT before the agent part: the coordinator asks Skills and Rules if their writers lose comments too. If they do, the line edit goes into Extras, and the coordinator says so before this card is built.

## Acceptance Criteria
- [ ] One line-edit implementation serves the agent writer and the schedule writer (or Extras, if the coordinator says so).
- [ ] A test: an edit of one key leaves each other byte of the file unchanged.
- [ ] Each new test red, then green.

#bug