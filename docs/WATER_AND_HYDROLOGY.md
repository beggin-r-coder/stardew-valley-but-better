# Water

The river bends around x=48 and crosses cell boundaries. Each worker builds the water surface for its own 32 m cell from the same grid and diagonals as the terrain. A square with any submerged corner gets two water triangles. Terrain covers the dry part. Vertex colour carries signed depth for the foam and shallows. Wet terrain retains its full grid at a distance so a coarser mesh cannot cut through the water.

Frontier.watercourse uses the shared water shader. Each row of submerged square centres becomes one or more fishing volumes. This approximates the shore to within the grid resolution. Geography.height still controls raised crossings. Check both banks, the bridge deck and the coast when changing widths.

## Southreach

A spring cascade above the first bridge uses cascade.gdshader, a stepped rock shelf and quality-scaled mist. Its position follows the river centre at z=49.

Seeded lakes occupy off-road cells. A guaranteed basin lies in cell (-2,2). Lake fishing uses the pond table. Submerged cross sections define the casting volumes.
