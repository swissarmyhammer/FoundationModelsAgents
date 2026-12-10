---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m98h1thbkxtfmwqqfn99pqfz
  text: |-
    2026-12-07, USER answer (through the coordinator; contract TestudoApp f4ba0f73): "One Mac fires it". A schedule has a `machine` field, by default the Mac that made it. Only that Mac fires it. Each other Mac shows it as on another Mac. An edit can move it. Open: the folder of a user-layer schedule; a missed firing.
    Also a RULE of this computer: each swift build, swift test and review that builds runs through `lockf /tmp/swissarmyhammer-build.lock <command>`, one command for each lock.
  timestamp: 2026-12-07T15:13:12.747404+00:00
- actor: claude-code
  id: 01m98hma55wtkw1jd0qyvgxdw9
  text: |-
    2026-12-07, the two last USER answers (through the coordinator). No question of the design is open now.
    - "A folder field": a project schedule starts in its project folder. A user-layer schedule has an optional `folder` field, by default the folder of the session where it was made. With no folder, the host makes a new empty folder for that schedule in the app container.
    - "Run it one time": a schedule that was due while the app was closed fires one time at the start, also after several missed firings; `missedCount` shows how many were missed (the rule of today).
    All three: `machine` (one Mac fires it), `folder`, missed firing runs one time.
  timestamp: 2026-12-07T15:23:18.565542+00:00
position_column: done
position_ordinal: ffea80
title: 'Schedule noun: the accepted design (2026-12-07)'
---
The design of the top-level noun `schedule`, accepted by the coordinator on 2026-12-07. Cards S1 to S7 follow from it. Order: restore card 01M974KCEZ96XESQH2STXJB9HE first, then S1-S4, then point 3 (Extras 4f2922f cards), then S5-S6, then S7.

## Accepted
- Definition: `<layer>/schedules/<id>/SCHEDULE.md` in the user or project layer. Frontmatter: title, schedule (normalized form), scheduleText (English text or none), timeZone, agent (default `default`), until, count, enabled, tags, folder, notify (optional session). Body: prompt.
- State (state ACTIVE/PAUSED/ENDED, endReason, nextFiring, lastFiring (new), lastResult, liveRunId, runCount, skippedCount, missedCount): one record for each schedule and each machine, through a store protocol of the host. A record of what occurred, not a cache. Never in the synced file.
- enabled=false gives PAUSED. ENDED only from until, count, or a one-time schedule that fired.
- `enable schedule` on an ENDED schedule is refused, with a corrective that says why and what to do: an edit of `until`, `count` or the schedule makes it ACTIVE again (the edit must do that, and the corrective says so).
- "Run it now" is `start schedule`, verb alias `run`, GraphQL `startSchedule`.
- ONE scheduler for each process, over the merged catalog of the user layer and the open project layers. It replaces the scheduler of each session.
- A firing with no open session goes through a seam of the host that starts a new root session in a folder with the agent and the prompt. `notify` (optional session) also gets the result as mail when it is open.
- `agents` answers an op with the noun `schedule`, and `schedule agent`, with the corrective "use the tool schedules".
- The `schedules.json` files of sessions (ACPAgent ScheduleFileStore) end with no import; the host logs each one one time.
- Tool `schedules` is not a direct tool of a session by default. Operations: list, show, search (alias find), add, edit, remove (alias cancel), enable (alias resume), disable (alias pause), tag, untag, start (alias run). Pages of 10. Each verb also in GraphQL.

## Open, with the user (through the coordinator)
- Missed firings while the process was down: run one time (today) or skip.
- The same schedule on more than one Mac (synced user layer, shared project layer). Recommended: a `machine` field.
- The folder of a user-layer schedule. Recommended: optional `folder`, else a new empty folder in the app container. A project-layer schedule starts in its project folder.

## Cards
- S1 Item and file: ScheduleDefinition, SCHEDULE.md reader, rules and diagnostics, layer scan, catalog build.
- S2 Writer: add, edit, remove, enable, disable, tag, untag.
- S3 State store protocol for each machine; the scheduler for each process; watch, reload, restart, missed firing; the clock is a seam.
- S4 Firing seam of the host; optional notify mail.
- S5 Tool `schedules`, SchedulesAliases, pages, conformance (needs Extras 4f2922f).
- S6 Endpoint `schedules`, mutations for each verb, scheduleCursor/scheduleChanges, GraphQLPage, conformance (needs Extras 4f2922f).
- S7 Remove the schedule parts from `agents` tool and endpoint, with the correctives.

#design