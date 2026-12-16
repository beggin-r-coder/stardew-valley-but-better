# Terrain

Geography samples a shared 33 × 33 grid per cell. Mesh vertices and HeightMapShape3D use the same height array. Normals use central differences outside the cell, avoiding local clamping. At the south gate, convert baked heights to metres using the original 0.5 scale and blend over twelve metres.

frontier.gdshader receives biome colour and UV data for distance to trails and the river. Bind new nearest-filtered textures in Frontier.setup. Keep the terrain collider named Terrain for farm and construction queries.

Version 2 combines FastNoiseLite fields and global slopes. A halo of height samples supplies edge normals. Distant detail drops interior triangles while preserving the edge ring. Generated foliage height follows the same mesh triangles.
