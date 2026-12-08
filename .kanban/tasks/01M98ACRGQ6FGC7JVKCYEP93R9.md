---
assignees:
- claude-code
position_column: done
position_ordinal: ffbf80
title: 'Core operations of the agents tool: enabled in edit, find agents into search, remove schedule, send agent without the caller branch'
---
## What

Orders of the user (2026-12-07): "tools that have 'redundant methods' with the core and eliminate them. unique methods like `run agent` are cool", and "enable and disable need to be part of our standard operations". Contract TestudoApp 7ae20851: `enable <noun>` and `disable <noun>` are standard operations of each noun with an `enabled` state; in the endpoint they are `enabled` in `update<Noun>`, and `edit <noun>` of the tool takes `enabled` too. Wait for the id of the conformance check of Extras before code.

## Changes (rows of the audit of 2026-12-07, verified at c7b7950)

- `enable agent`, `disable agent`: STAY. `edit agent` of the tool gets `enabled`.
- `find agents` (A3): REMOVE. It is the same `searchAnswer` as `search agents`, over the agents that can start, with no cursor. A search also gives an agent that is off; the guide of `query` says that `enabled:true` keeps only the agents that can start.
- `findAgent`: wait for the word of Extras.
- `pause schedule`, `resume schedule` (A5, A6): become `disable schedule` and `enable schedule`, the standard operations, with `pause` and `resume` as verb aliases for the noun schedule. `edit schedule` keeps `enabled`.
- `cancel schedule`: the canonical name is `remove schedule`, with `cancel` as an alias.
- `send caller` (A9): STAYS. The branch of `send agent` for the id of the caller goes away.
- `Schedule.enabled` (A11): STAYS; it is `state == ACTIVE`.

## Acceptance Criteria

- [ ] `edit agent` has `enabled`, with a test.
- [ ] `find agents` is gone, and `find` reaches the search.
- [ ] `enable schedule`, `disable schedule` and `remove schedule` are the operations, and `pause`, `resume` and `cancel` reach them.
- [ ] `send agent` with the id of the caller gives the corrective of an unknown run, with a test.
- [ ] The docs, the goldens, the first sentences and the skills of the marketplace agree.

#feature