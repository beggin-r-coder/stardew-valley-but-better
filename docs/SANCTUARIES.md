# Southreach regions and sanctuary art

New journeys use generator 4. The opening route still passes through Greenwatch, meadow and Rimehold. Beyond this approach, the inland regions follow a 192 m grid warped by low-frequency climate noise. The western shore stays coastal. The first four inland centres preserve access to all seven trading climates even on the 512 m map. Older worlds keep their saved generator, posts, encounters and resource anchors.

All versions sample neighbouring colours at four-metre intervals with a 12 m margin on both sides. The shared samples keep the edges of streamed terrain aligned. Vegetation uses the climate at each plant with up to seven metres of scatter per axis. Plants are batched by climate and species, so a border chunk can require more draw calls.

The shrine in the clearing's western forest and the frontier's Twin Stones use hooded guardians. Cavern doors and Fallen Road sites use the same ivy and radial masonry arch. These meshes use the house shader and its player reveal effect. The new details are decorative and leave interaction targets and collision shapes unchanged.

## Checks

After Godot import, run with a disposable save directory.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/frontier_probe.tscn
```

The probe checks climate access, a continuous patch of snow, identical shared edge colours, and one climate per planting. For visual inspection, use the grove probe with `-- --shots` on a display. Check the forest shrine near (-30.5, -22) and a cavern one chunk south of the first post for the arch silhouette.
