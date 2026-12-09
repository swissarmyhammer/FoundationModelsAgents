---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9c6554cj8jbtsbqsktscn7c
  text: '2026-12-08, Extras main fada08f has the overload for D1: OperationDescriptor.descriptors(of: [AnyOperation(…)], resolver: OperationResolver(nouns:)) and catalogGroup.derivedFieldMarks(toolName:descriptors:operations:). It gives the same marks as the tool form, with no runner and no context. D2 was taken: start agent, send agent and send caller = delegate; cancel agent = change; check agent = read. The schedules half is done. The agents marks derive once at the init of AgentsGraph from the one full-grant operation list.'
  timestamp: 2026-12-09T01:19:45.292588+00:00
- actor: claude-code
  id: 01m9c9h92d0yc2pfmzk5phrnp3
  text: '2026-12-08, Extras main c66f7ba (a named break released by the coordinator): the gate DENIES a mutation with no operation mark (UNMARKED_MUTATION), and the group check reports each unmarked QUERY. cursor and the feed get empty marks by themselves there. ACPAgent takes c66f7ba only together with our marks. The lane moves Extras to c66f7ba+, and deletes our own cursor-mark merge if Extras gives it (this also fixes the 2 review findings). It adds a test that a person''s updateAgent and updateSchedule pass the gate. Commits so far (local): 5d77941, 873c34b, 861c0b5, e892ab9.'
  timestamp: 2026-12-09T02:18:48.269973+00:00
position_column: done
position_ordinal: ffd880
title: 'PRIORITY: every field of the agents and schedules groups has a declared mark (derivedFieldMarks)'
---
Coordinator 2026-12-08, PRIORITY: ACPAgent lane K (the graphql mount) cannot merge without it. FACT: since Rules 520c262 the gate sends each mutation field with NO operation mark to the rule check with EVERY action fact (change, delete, network, send, delegate), so the builtin rule secrets-out is a candidate and the judge model runs: a person's edit in an unmarked group (enable, tag, rename) waits 3-7 s, and is refused when the judge model is not loaded. The user's rule stays (a person's mutation gets the same checks as a model's); the fix is that each field carries its DECLARED facts.
DO: the endpoint's `fieldMarks` returns `GraphQLCatalogGroup.derivedFieldMarks(tool:operations:)` (Extras 1fa4cfb or newer; the feed mark in 4f4165f), with a rename map where a field's operation has another name, and a declared GraphQL-only operation for a field with no tool operation. NO root field, no feed, and no field that gives content is left without a mark. AgentsGraph has no field marks today (step 3 point 6 was skipped); SchedulesGraph has some.
Tests: the group check reports no unmarked field; a plain edit (enable, tag, rename) has the fact `change` and no `network` or `send`; a field that gives content has its read operation; the work verbs (startAgent, sendAgent, cancelAgent) have their facts (delegate, send).
Then send the main id to foundationmodelsacpagent-76 and the coordinator: "each field of agents and schedules has a mark", or the list of fields that cannot have one yet, and why. #surface