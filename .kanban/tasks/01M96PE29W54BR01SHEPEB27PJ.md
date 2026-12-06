---
position_column: done
position_ordinal: ffb080
title: Remove the limit of 4 concurrent agents and other limits with no source
---
## Why

Rule of the user (2026-12-06): no limit, size, count or timeout without a named source: a real constraint, a measurement, or a decision of the user. A read-only audit of 2026-12-06 found the numbers below. Each one loses or cuts data with no signal, or refuses a correct call. Confirm each fact in the code first. For each number choose one: remove it; read it from the thing that owns the limit (the context of the model, the input limit of the embedder, the operating system); or, if a limit must stay, say the source in the code and tell the caller when it applies (a mark, a count, a flag). Do not replace a number with another number. If the correct source needs a decision, ask the coordinator with the facts.

## What
- `Run/AgentEnvironment.swift:73` `defaultMaxConcurrentAgents = 4`: `start agent` is refused at the limit. Decision D72 records that the 4 is not a decision and that the user wants no limit; the model pool owns the load. Remove it.
- `Run/AgentEnvironment.swift:76,79` depth 3 and 100 kept runs: `check agent` of an older run fails.
- `Schedule/AgentScheduledTask.swift:23` `defaultLifetime` 7 days: a recurring task with no end ENDS after 7 days with no stated source.
- `Tool/AgentsToolDescription.swift:151` `cutDescriptionLength = 200`: the model reads a cut description of each agent (the same number is in Skills `Registry/SkillsRegistry.swift:1351`).

## Done when

- No number of the list is in the code without a named source, and no cut or loss is silent; a test proves each case. #no-made-up-limits