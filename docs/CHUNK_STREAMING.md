# Streaming and diagnostics

Frontier prioritizes the current cell, then rings around it. Low targets nine cells, other presets 25. At most two worker jobs run. Workers produce numerical arrays. Terrain, collision and water arrive together. The waterfall, then nature (resource nodes, wildlife, wisps, foliage lists), then structures and people (`furnish`: posts, landmarks, shafts, encounters), then instanced foliage follow in stages. Stale results are dropped. The soft budgets are 2 ms on Low and 3.5 ms otherwise. Each frame always runs one stage; it starts another only if that stage's measured mean cost still fits. A single stage can still exceed the budget.

Tree meshes (`scripts/world/grove.gd`) are procedural: painting the leaf atlas and building the geometry took up to 20 ms the first time a species and climate appeared. After `populate` lists a cell's trees, `PropBatch.request_trees` bakes any missing species on a worker. The streaming path keeps the cell pending until they are ready; the main thread only uploads the arrays and texture. Synchronous loads (travel, saves, web) wait for or build them in place. Climate-tinted card materials are cached per prop and climate instead of being duplicated for every cell. Travel and cold loads finish the destination immediately. Web generates synchronously.

Terrain has a coarse index buffer that retains each perimeter vertex. Far decoration uses visibility ranges. Quality controls affect density and rendering without changing resource positions. The performance overlay shows seed, active cells, jobs and peak integration time. In debug builds F3 adds a world inspector, biome and post lookup, cell teleport and reload, a repeated jump test and PNG overview export to user://southreach.png. The white outline indicates loaded cells. The CLI probe reports mean and maximum stage times separately from total per-cell integration.

## Profiling (`tests/smoke/stream_probe.tscn`)

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/stream_probe.tscn
```

Options after `--`:

| Option | Effect |
|---|---|
| `--quality=0..3` | quality preset (default 2) |
| `--cells=N` | how many cells to sprint through (default 12) |
| `--speed=M/S` | override walk and run speed |
| `--ab` | pause one kind of node at a time during the walk and compare frame times |
| `--attribute` | the same, standing still, by subtree |

The probe sprints south from the first post. It reports:

- the frontier's own time per frame, and the whole frame split into physics, script processing and engine work;
- each streaming stage (`Frontier.prof`), and any blocking catch-up load (it fails if there is one);
- fast-travel arrival;
- cavern and village transitions, and save and load.

These timings are CPU only, with no GPU or shader compiles. They compare builds on one machine and are not phone frame times.

Sprinting 12 cells, quality 2, headless on a 4-core x86 container, before and after the point-5 changes:

| | Before | After |
|---|---|---|
| Frame median | 4.9–5.2 ms | 3.2–3.6 ms |
| Frame p99 | 9.2–10.9 ms | 6.5–9.1 ms |
| Frames over 16 ms | 1–2 | 0–1 (the one not from streaming) |
| Worst streaming stage | 19–20 ms (first tree bake) | 5–7 ms |
| Tree commit stage, mean | 1.3 ms | 0.4 ms |
| `frontier_probe --stress` worst stage / integration | 56 / 61 ms | 24 / 27 ms |

- **Low quality:** streaming also kept ahead at 18.7 m/s, more than twice sprint speed.
- **Transitions:** fast-travel arrival blocks for about 7.5 ms, cavern entry for 10–16 ms and loading a save for about 27 ms. All happen behind the screen fade.
