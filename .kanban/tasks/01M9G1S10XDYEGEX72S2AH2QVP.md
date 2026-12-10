---
assignees:
- claude-code
position_column: done
position_ordinal: ffed80
title: The notice of a call record that fails uses PersonNotice.Kind.notSaved
---
From card 01M98E5PD5 (fa2f626): the notice "The result of … couldn't be saved. It may run again when the app starts." uses `.changed`, because Extras had no kind for a fault. Extras main 9b6f914 adds `PersonNotice.Kind.notSaved`: `PersonNotice(noun: "agent", itemID: id, itemName: name, kind: .notSaved, detail: "It may run again when the app starts.")` gives "The result of the agent “<name>” couldn’t be saved. It may run again when the app starts."

Work: move the Extras pin to main 9b6f914 or newer (check that main builds there; Extras main may hold other breaks after 2ba803a), use `.notSaved` and the Extras text, and update the test that checks the text.

#bug