---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m99cbhdx2tzgqyxb85tkxrrx
  text: '2026-12-07, Extras main feebbb0 and 11a0953, docs/SHARED-SURFACES.md (sections "Tags", "The catalog column of the Trash", "Answers") answer the open points. For an agent and a schedule: `NounAliasTable.makeCatalog(singular:plural:trash: true)` gives `trash` (aliases remove, delete, rm, del), `restore` (untrash, putBack), `empty trash` and the root fields; change no table by hand. `list agents` with `is:trashed` is the Trash (lists take `filter`, lane C). `emptyTrash(ids: [ID!], layer: String): EmptyTrashPayload!`; `trashID: ID` and `trashedAt: String`, null when live; only a LIVE item in a WRITABLE layer refuses a restore; `restore` has the fact `.change`.'
  timestamp: 2026-12-07T23:10:22.653582+00:00
- actor: claude-code
  id: 01m99cxvcc715neczh6sk98px9
  text: '2026-12-07, final names (Extras docs/SHARED-SURFACES.md at 5550500): `TrashEntry.url` is the renamed item; `entries()` gives [] with no throw for a layer with no .trash; `empty(nil)` removes each ULID folder, also a broken one, and gives `TrashEmptied { entries, unreadable: [URL] }`; a restore is refused only by a live item with the id in the layer that the restore writes to; `layer` is a String at the endpoint and the tool, an unknown one gives `INVALID_<NOUN>`; `TrashEntry.trashID` is a String; the item type has `uncovered: <Noun>`, `trashID`, `trashedAt`; each mutation takes one `input`. A package reads its Trash entries as items with `Trash.metadataKey` true and writes no `trashed` test and no skip of its own: the registry gives the default.'
  timestamp: 2026-12-07T23:20:22.668222+00:00
- actor: claude-code
  id: 01m99d0m0p07cqfr7a1drj4pt6
  text: '2026-12-07 (Extras after ded08e1): `is:trashed` with no other order is newest first by trashedAt, then by id.'
  timestamp: 2026-12-07T23:21:53.430812+00:00
- actor: claude-code
  id: 01m99dv1nh61fd8nj5k6vsk54a
  text: '2026-12-07: the registry''s Trash default is on registry main b6efcb8 (key `SearchMetadata.Key.trashed` = `Trash.metadataKey`); take it together with Extras 3b87d48 or later. A list filter calls `query.matches(item, defaultQuery: nil)`; a change feed calls `query.matches(item)`; the package gives only `Trash.metadataKey`.'
  timestamp: 2026-12-07T23:36:19.377981+00:00
- actor: claude-code
  id: 01m99e642wm5ck0wjccmmnag4f
  text: '2026-12-07, Extras docs/SHARED-SURFACES.md 4e9adf4: the ONE Trash order is the trash id descending, `Trash.isNewer(_:than:)`; a trashed item gives its trash time as `updated`. Extras LayerTrash goes to main first (before tags and the column); the registry default is on main at b6efcb8.'
  timestamp: 2026-12-07T23:42:22.300421+00:00
- actor: claude-code
  id: 01m99eh3h374f4hn97wxe6sq1d
  text: '2026-12-07, decided (Extras 201f780, answer 11): the Trash is NOT in the search index. Give only LIVE agents and schedules to the index; `list <nouns>` with `filter: "is:trashed"` is the one way to see the Trash; `search <nouns>` with a query that names `trashed` gives ONE corrective from the registry, `Trash.searchCorrective(nouns:)`.'
  timestamp: 2026-12-07T23:48:22.179143+00:00
- actor: claude-code
  id: 01m99jnhb0msdbbz06m28gjdxe
  text: '2026-12-07, Extras main 59ceb67 (add only): `LayerTrash(root:noun:)` with `trash(_:at:)` (one rename to `.trash/<noun>/<ULID>/<encoded path>`, any depth, so both forms of an agent work), `entries()`, `restore(_:)`, `empty(_:) -> TrashEmptied`; `TrashEntry`, `TrashError`; `Trash.isInTrash`, `isNewer`, `unavailableCode(nouns:)`. Each DotfolderStack walk skips `.trash`. DotfolderStack now refuses a relative path with a `.` or empty part (check the agent and schedule scans and writers on the move). The column (K1) and tags follow.'
  timestamp: 2026-12-08T01:00:41.696171+00:00
- actor: claude-code
  id: 01m9a1s38g09zjfbq8t0qb36cm
  text: '2026-12-07, merged and pushed: 2ad452c, 8691012, 3b38cda, b8bb7d2, merge 419bc0e (onto the tags), 9a7d413 (a trashed agent''s tags are the tags of its file in the Trash; the facts entry belongs to the live agent), cc02fae (review: one layer helper, one trash-operation helper, TrashLayerScope enum). Full run 1475 pass, 2 known issues. Known problems: 17 of the schedule noun (S5 7, S6 10); 1 on this card: rule 7 of the endpoint check wants `emptyTrash(input: EmptyTrashInput!)` while the Trash column wants an optional input (Extras conflict, asked the coordinator). Host change: ScheduleStateStore.delete(_:) (ACPAgent must add it). S5 calls ScheduleWriter.trash/restore/emptyTrash/trashedCopies, then ScheduleRunner.renewRecord(of:) after a restore and forgetRecords(of:) after an empty; S5 needs a list entry for a trashed schedule with Trash.metadataKey.'
  timestamp: 2026-12-08T05:24:46.992792+00:00
position_column: done
position_ordinal: ffc580
title: Trash of an agent and of a schedule (Extras LayerTrash, SHARED-SURFACES.md)
---
From the coordinator (2026-12-07). Extras main 4a10b6c `docs/SHARED-SURFACES.md` holds the accepted shared surfaces (read it there). The Trash of a file noun: `<layer root>/.trash/<noun>/<ULID>/<the original relative path>`, by one rename; no sidecar, no .gitignore; `LayerTrash(root:noun:)` with `trash(_:at:)`, `entries()`, `restore(_:)`, `empty(_:)`; `restore` refuses an existing target with `<NOUN>_EXISTS`; the answer of `trash` names a lower-layer copy that becomes visible; no size or age limit. A restore of a schedule restores its file only; its record starts new.
Work in Agents: `remove agent` and `remove schedule` move to the Trash (LayerTrash), with the operations of SHARED-SURFACES.md (for schedules, S5 then has `trash schedule`, `restore schedule`, `empty trash`; `remove schedule` deletes the state record only at Empty Trash). Write against the text with NO build until Extras pushes the code; then build, test red then green.

## Acceptance Criteria
- [ ] remove agent / remove schedule move the folder to the Trash; restore and empty work as SHARED-SURFACES.md says.
- [ ] Tests red then green after Extras pushes LayerTrash.

#schedule