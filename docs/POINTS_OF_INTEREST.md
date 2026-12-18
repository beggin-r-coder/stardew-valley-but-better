# Discoveries and encounters

The eleven landmark resources in data/landmarks use PointOfInterestDefinition. They draw on shared PixelProps and RewardCache. The courier satchel has a fixed location in cell (-1,1) and grants a spirit charm. All other sites use seeded weights, slope checks and biome filters. The sealed vault opens for 3 spirit essence and leads to a boss hall; see the Phase 5 report. Discovery and claiming are separate events.

Add a resource to Geography.LANDMARKS before the unique courier. Specify up to three valid prop IDs, a loot item, discovery text, radius and guard rule. Keep the same cell key for a one-time reward. Caves, posts and fishing lakes have separate placement logic.

Regional enemies use data/enemies resources with per-species names, stats and coat colors. Add a definition and select it from the biome resource. The five new variants share the existing slime, boar and spirit animations. Spawn rolls have their own seed. Zone cooldowns persist as game-hour deadlines. Direct steering probes nearby geometry for walls and new buildings. Distant encounters do not retain individual paths or live actors.
