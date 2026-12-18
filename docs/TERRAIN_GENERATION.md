# Terrain

Geography samples a shared 33 × 33 grid per cell. Mesh vertices and HeightMapShape3D use the same height array. Normals use central differences outside the cell, avoiding local clamping. At the south gate, convert baked heights to metres using the original 0.5 scale and blend over twelve metres.

frontier.gdshader receives biome colour and UV data for distance to trails and the river. Bind new nearest-filtered textures in Frontier.setup. Keep the terrain collider named Terrain for farm and construction queries.

Version 2 combines FastNoiseLite fields and global slopes. A halo of height samples supplies edge normals. Distant detail drops interior triangles while preserving the edge ring. Generated foliage height follows the same mesh triangles.

## Generator 3: the clearing seam

New journeys use generator 3. The two earlier generators are unchanged, so existing worlds keep their terrain.

- **Gate row.** Frontier.setup reads a rim profile along z = 38 (`Geography.rim`, one sample per metre from x = −78). Inside x −40…44 the profile is the clearing's last heightmap row, the same data the earlier generators used. Outside that range it is the gate row of the backdrop hills. Generator 3 blends every gate row toward that profile. The blend distance grows with the height difference, from 12 m up to about 40 m, so tall hills get a walkable skirt. Earlier generators blended to a flat 0.6 m outside the clearing, and the frontier there met the backdrop hills with a gap that showed the sky.
- **Ground.** frontier.gdshader has a `fringe` term that fades out over `fringe_depth` (34 m) south of the gate. Inside the fringe it paints the clearing's palette: sun-dappled turf, forest litter and soil patches, plus the clearing's two-band light. A dithered, noise-shaped front hands over to the biome colour, so there is no straight line. This applies to every generator version because it only changes shading.
- **Trees.** In `Frontier.populate` the clearing's woodland (the `WOODLAND` ids) replaces and adds canopy trees within 46 m of the gate, thinning with distance. This only changes cosmetic cover, so it also applies to every version.
- Saves accept generator versions 1 to `Geography.VERSION`.
- Run `tests/smoke/seam_probe.tscn` with a display to capture the seam from seven viewpoints.
