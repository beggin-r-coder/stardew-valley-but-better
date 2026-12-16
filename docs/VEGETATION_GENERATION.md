# Vegetation

The first four separated candidate sites are harvestable ResourceNodes. Remaining points form two dictionaries of instance transforms. PropBatch turns each sprite group into a MultiMesh. DecorField scales cosmetic instances with the existing vegetation slider.

Use IDs in assets/environments/props/props.json, with correct anchors and pixels per metre. For harvestables add a data/world/resource_nodes resource, set its tool, yield and respawn interval, and reference its filename stem from the biome table. Avoid moving a previously shipped harvest ID.

Harvest and vegetation sequences split after the initial resource candidates. Changes to density do not move deposits. Construction footprints mask decorative instances across cell boundaries.
