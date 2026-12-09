---
assignees:
- claude-code
position_column: done
position_ordinal: ffe280
title: The mark of Query.machines names list diagnostics as a stand-in (Extras check limit)
---
2026-12-09: the new GraphQL-only query `machines` of the schedules group needs a read mark. The Extras operation check reads one field for each operation (the first coordinate in sorted order), so a mark of `list schedules` on `Query.machines` moved the check off `Query.schedules`. As a stand-in, `machines` has the mark of `list diagnostics` (same facts: a read only), written in SchedulesGraphGroup.fieldOperations. Asked Extras for either an operation check that reads each field, or a declared GraphQL-only read mark with no operation. When Extras answers: change the mark, and test that the gate and the group check stay green. #surface