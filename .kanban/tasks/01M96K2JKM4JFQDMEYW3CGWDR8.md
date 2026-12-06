---
position_column: done
position_ordinal: ffaf80
title: A local marketplace folder with no path serves its agents
---
## What

A marketplace that is a local folder with no `path` has the layer root `<folder>/skills`. The agents reader reads `<layer.root>/agents/<id>/AGENT.md`, so it does not find `<folder>/agents`. FoundationModelsMarketplaces (its task ^exx0w1w) now lists the agents from `MarketplaceLayer.marketplaceRoot`. This package must read from the same root.

## Change

Use a layer with the root `MarketplaceLayer.marketplaceRoot` (a public member, no new name) in three places:

- `Registry/AgentCatalogLayer.swift:43` (the scan)
- `Registry/AgentRegistry.swift:344` (the watched roots)
- `Run/AgentBodyRenderer.swift:128` (the partials)

For a git source and for a local folder with a `path`, `marketplaceRoot` is the same folder as `layer.root`, so they do not change.

## Rules

- The watcher must not watch the `.git` folder of the marketplace folder.
- `<folder>/skills/agents/<id>` is no longer served. Put this in the changes list.
- An agent in `<folder>/agents` uses the partials of `<folder>/_partials`.
- Do this after ^f1t1gvv (the import of FoundationModelsMarketplaces), against the Marketplaces commit that the coordinator sends.

## Tests

- A local folder with no `path` and an agent in `<folder>/agents/<id>/AGENT.md`: the agent is listed, shown and can run.
- A git source and a local folder with a `path`: no change of behavior.
- A change in `.git` gives no reload. #tool-consistency