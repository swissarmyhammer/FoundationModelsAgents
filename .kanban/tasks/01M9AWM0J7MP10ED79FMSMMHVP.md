---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9ax9gprpnetbvrnhev2qx1t
  text: '2026-12-08, GO from the coordinator: Router main 89fdc87d (session Trash, on Extras 25d493e). Do it after the S7 push. Router breaking changes: archive -> trash, unarchive -> putBack, SessionFacts.archivedAt -> trashedAt, the error .trashedSession, SessionQuery.trashed defaults to false, and the NEW REQUIRED SessionUsageStore.removeUsages(of:).'
  timestamp: 2026-12-08T13:25:36.600557+00:00
- actor: claude-code
  id: 01m9axa7ma94thmmqkx6zrv1gb
  text: '2026-12-08, Router 89fdc87d breaks (from Router): archive/unarchive -> trash/putBack, the new emptyTrash, archivedAt -> trashedAt, SessionState.trashed, SessionQuery.trashed defaults to false, the NEW REQUIRED SessionUsageStore.removeUsages(of:), SessionDeletionHost. A git grep of Sources, Tests and IntegrationTests for archive(, unarchive, archivedAt, SessionUsageStore, SessionQuery and .archived finds NO use, so these breaks do not touch this package. Check again at the build.'
  timestamp: 2026-12-08T13:26:00.074241+00:00
- actor: claude-code
  id: 01m9ayxqwnkej4w3sb28233qhd
  text: 2026-12-08, Router main is now f11db5d9 (^d0gz6qd), so use it in place of 89fdc87d. index.md reads and writes only `trashedAt`, and an old file with only `archivedAt` reads as NOT trashed. This package writes no index.md archive key, so it is not touched.
  timestamp: 2026-12-08T13:54:07.893914+00:00
- actor: claude-code
  id: 01m9az7w50d26cmfzy4y2b5yt7
  text: '2026-12-08: Multitool main 57198880 (on Extras 25d493e, Router 89fdc87d, registry 66ab5ff), with no breaks. Only IntegrationTests uses Multitool (IntegrationTests/Package.swift), so move its pin there with the others. The registry is now 66ab5ff (>= 26fcbdd).'
  timestamp: 2026-12-08T13:59:39.936747+00:00
- actor: claude-code
  id: 01m9b24hnvcm8x5k7tpgn2eh42
  text: '2026-12-08, PUSHED: 97b2eac, fdd19f6, 9016ccb (origin/main 9016ccb). The final pins, which are the same in the root and IntegrationTests, are each main at this time: Extras 44c9927, Router c968512, registry b153d9d, Skills 539ca26, Marketplaces 8401936, FolderWatch 3ffa341. The commit text of 97b2eac names older ids, because main moved before the push. The full run passed 1481 tests with no warnings, IntegrationTests builds, and the review has 0 findings.'
  timestamp: 2026-12-08T14:50:16.635785+00:00
position_column: done
position_ordinal: ffcc80
title: 'The one pin move: Extras >= 25d493e, registry >= 26fcbdd, Skills, Router new main'
---
Coordinator 2026-12-08: ONE pin move when Router sends the id of its main with `trash-sessions` merged (Extras from 5bf1fa5 does not compile with Router 3df8ee37). Extras 25d493e or newer (session Trash 5bf1fa5, tags 4b2f916, K1 97e4e5f, show with no id 040d345, K2 67aeb60, A0 25d493e), registry >= 26fcbdd, Skills newest, Router new main. With it: step A (01M9AWCY24), the K2 unknownKeys fix ("The field unknownKeys of <Item>Page is not [String!]!." + the two filter texts), the agent reference (01M9APGJTQ). Package.resolved files are git-ignored: move both (root + IntegrationTests). WAIT for Router's id. #pins