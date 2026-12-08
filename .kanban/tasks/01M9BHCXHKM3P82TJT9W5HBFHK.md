---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bhreerk5f18hzzh25rg505
  text: '2026-12-08, evidence at registry 7b6da5a, which contains f0b4e98 (one run, on the remote Mac; the pin is restored to 7dcd617). Test 1 (hiddenQuery, constant embedding 8 × 0.5): expected the 4 visible ids, got [] with no hit. Test 2 (laterQuery "translate the documents", constant embedding): `.first == later-agent` gives "<not evaluated>", so the search threw or gave nothing. Sent to the registry and the coordinator. My reading: f0b4e98 rule (A) gives no long value to an item with no BM25 place when the cosine ranks all the same, so hits are lost, not reordered. On coordinator order: DO NOT change the tests; the registry decides better or worse.'
  timestamp: 2026-12-08T19:23:17.336431+00:00
- actor: claude-code
  id: 01m9bjvrq6v46a7dvayescj4j4
  text: '2026-12-08: a STANDALONE repro (no Agents code) is at /tmp/sah-shared/agents-registry-repro/. It is RED at registry 7b6da5a and GREEN at 7dcd617, with the same Extras and Ranker, so the cause is the registry change. Test 1 (a query in the hidden agent''s words gives 0 hits with a constant embedding) reproduces; test 2 (the order of "translate the documents") does not reproduce in the repro, and needs the reload path or fuller metadata. Sent to the registry and the coordinator. Our pin stays 7dcd617, and our tests are unchanged until the registry decides.'
  timestamp: 2026-12-08T19:42:34.726362+00:00
- actor: claude-code
  id: 01m9bktgmntkk5rjyeb0et3pbj
  text: '2026-12-08, the REGISTRY FIXED IT: main 0dc87ee reverts rule (B) of f0b4e98. Rule (B) gave each visible agent no place before the first embed, because the rare words were only in the hidden agent. Test 2 was a second defect: a cosine tie put first-agent before later-agent. Our repro is now the registry test AgentSearchReproTests, with NoLostHitTests. NEXT: move the registry pin to 0dc87ee (swift package update FoundationModelsMetadataRegistry in the root and IntegrationTests, no slot) after the ACPAgent schedule card commits on main. Both FindAgentsTests must pass with no change to our tests; then close this card. SearchHit.row(noun:) comes next from the registry (step 3 point 5).'
  timestamp: 2026-12-08T19:59:22.261086+00:00
- actor: claude-code
  id: 01m9bmv2jmnz7bck8adwvs0xay
  text: '2026-12-08, agentviewkit-0b (the owner of FolderWatch): FolderWatch main 564c0b9 fixes a start cost (about N² path work on one serial queue), with no API change. It is added to this pin move, together with the registry.'
  timestamp: 2026-12-08T20:17:09.204569+00:00
- actor: claude-code
  id: 01m9bnf9dcks933stwrzxmpzqw
  text: '2026-12-08, registry main af52c8f holds the forward fix (the rule of 38ebfe1, which our run passed on the branch: 34 search tests) and SearchHit.row. Only the order of the retrieval search changes; no item is lost. The pin lane takes af52c8f or newer.'
  timestamp: 2026-12-08T20:28:11.564635+00:00
position_column: done
position_ordinal: ffd480
title: Registry f0b4e98 (paraphrase) makes two FindAgentsTests fail
---
2026-12-08: at registry main f0b4e98 (and newer), two tests fail: FindAgentsTests "the search gives each agent that the caller can see and no other" and "the search index follows each catalog of onReload". At 7dcd617 they pass, and main 018d30b pins 7dcd617 locally (Package.resolved is git-ignored, so a fresh resolve takes the newest registry and fails). Asked the registry what changed. Fix either our tests (if the new behaviour is right) or ask the registry for a fix; then move the registry pin. #bug #search