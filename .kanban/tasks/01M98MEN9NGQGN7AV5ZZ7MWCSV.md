---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9a73r20sz3bp4129gmpacfb
  text: '2026-12-08, pushed: 3746d54, 8942d0c, 83b7377, 4649aa3, 8ce2fe6, review fixes 7de4103, race fix b3208f7 (the reload step of the feed runs the scheduler pass before it reads; the race was in 8942d0c; a concurrent query may still give a duplicate `changed`, which the contract allows). Full run 1574 tests in 174 suites pass; IntegrationTests builds. All 28 S6 known problems gone; 3 new ones (the Extras contract row of schedule has no layer and no diagnostics column). Host: try SchedulesGraph(runner:machineName:). Decisions sent to the coordinator.'
  timestamp: 2026-12-08T06:57:58.848446+00:00
depends_on:
- 01M98ME7N12PWF924ZH4KPE984
- 01M98MEB3EHFT7Y89RRSFY2WBB
- 01M98MEEW6WVFZH9C2P5NMD4AB
- 01M988D6A98RY7VW99D93NSJSM
position_column: done
position_ordinal: ffc780
title: 'S6 Endpoint schedules: queries, a mutation for each verb, scheduleCursor and scheduleChanges, GraphQLPage, conformance'
---
From the design card 01M98GH6T7Y2SSYXH546E1SVBP. Each verb of S5 is also in GraphQL with the same parameters, aliases and result (contract rule 5), including `startSchedule`. Lists in pages (`first`/`after`, `items`/`nextCursor`). The change feed (`scheduleCursor`, `scheduleChanges`) moves here. A subscription test does not wait on a time: it uses a seam that tells when the subscription is open.

## Acceptance Criteria
- [ ] The endpoint conforms to the tool of S5.
- [ ] Each new test is proved red, then green.

#schedule