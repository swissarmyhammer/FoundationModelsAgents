---
assignees:
- claude-code
position_column: todo
position_ordinal: '9080'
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