---
assignees:
- claude-code
depends_on:
- 01M98ME7N12PWF924ZH4KPE984
- 01M98MEB3EHFT7Y89RRSFY2WBB
- 01M98MEEW6WVFZH9C2P5NMD4AB
- 01M988D6A98RY7VW99D93NSJSM
position_column: todo
position_ordinal: 8d80
title: 'S6 Endpoint schedules: queries, a mutation for each verb, scheduleCursor and scheduleChanges, GraphQLPage, conformance'
---
From the design card 01M98GH6T7Y2SSYXH546E1SVBP. Each verb of S5 is also in GraphQL with the same parameters, aliases and result (contract rule 5), including `startSchedule`. Lists in pages (`first`/`after`, `items`/`nextCursor`). The change feed (`scheduleCursor`, `scheduleChanges`) moves here. A subscription test does not wait on a time: it uses a seam that tells when the subscription is open.

## Acceptance Criteria
- [ ] The endpoint conforms to the tool of S5.
- [ ] Each new test is proved red, then green.

#schedule