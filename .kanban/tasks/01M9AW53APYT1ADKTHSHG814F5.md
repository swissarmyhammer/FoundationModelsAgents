---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9aw5t5kxcgjvqcss8na7s61
  text: '2026-12-08, Extras: the user layer root is `DotfolderStack.layers.first { $0.source == .user }?.root`, and the file name is ours. NSFileCoordinator does not merge two Macs'' edits of one synced file: the sync keeps one version or makes a conflict copy, so one entry is lost. RECOMMENDATION, which replaces "one file": ONE FILE FOR EACH MAC, `<user layer root>/machines/<hashed id>.json` with { name }. Each Mac writes only its own file with a plain atomic write, and a reader lists the folder. No lock, nothing from Extras. Sent to the coordinator under the 15-minute rule.'
  timestamp: 2026-12-08T13:06:06.643624+00:00
position_column: done
position_ordinal: ffe180
title: 'The machines file of the user layer: each Mac writes its own entry at host start'
---
User decision 2026-12-08 ("sure"): each Mac writes its own hashed id and display name into ONE machines file in the synced USER layer when the host starts, so a Mac with no schedule is in `machines`.
Rules: one file, one entry for each Mac keyed by the hashed id; a Mac writes only its own entry (read-modify-write of its key only); the write goes through the coordinated file write of Extras, and the path comes from the Extras path helper of the user layer (ask Extras; no second path rule here); a missing or undecodable file gives the list from the schedule files plus a diagnostic, never a failure; no network, no new store.
API proposal for the host (tell ACPAgent): ScheduleRunner gets `machineName`, and `start()` writes the entry (the host already calls start), or a separate `ScheduleMachines.announce(id:name:userLayer:)` if Extras' helper needs the layer. Tests: two Macs' entries survive each other's write; a bad file gives a diagnostic and the schedule-file list. Depends on the `machines` card. #schedule