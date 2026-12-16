# Region simulation

Generated terrain owns its props, fishing zones, creatures, brokers and wildlife. Frontier captures deposits, opened caches and encounter recovery times on eviction. ResourceRegrowth re-registers depleted objects on restore. One WorldSimulation supplies the authoritative clock.

ConstructionManager retains a single record per building and activates its physical view by anchor cell. Storage and production survive view removal. Occupied footprints and farm plots suppress generated foliage. Crops and station queues remain logical records, with growth based on the plot climate. Farm rendering uses the existing shared MultiMeshes. Account for player records separately from the terrain budget when testing large settlements.
