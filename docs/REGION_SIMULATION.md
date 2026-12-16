# Region simulation

Terrain eviction removes visual props and transient actors. It snapshots harvested nodes and opened caches. ResourceRegrowth removes unloaded node references and re-registers deadlines on restore. Construction records, inventories, crops and production stay with WorldSystems and continue using WorldSimulation. No second clock runs when the player travels.

This bounds generated terrain, not player construction cost. Profile very large farms separately before raising the existing limits.
