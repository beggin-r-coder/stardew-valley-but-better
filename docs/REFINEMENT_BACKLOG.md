# Refinement backlog (after Phase 3)

Each entry gives the current state, its limitation, the improvement wanted, and its dependencies. Priority: **P1** do next, **P2** soon, **P3** polish.

| Feature | State | Limitation | Improvement | Pri | Assets / deps |
|---|---|---|---|---|---|
| Device performance | Measured only on llvmpipe under Xvfb | No Android measurements at all; FPS numbers are meaningless | Profile Medium on 2–3 phones (frame time, thermals, shader hitches) | P1 | Device access |
| Tool repair UI | `Equipment.repair` and inventory durability exist | No player-facing repair; a broken tool must be replaced by crafting | Repair at the anvil/workbench for half the material cost | P1 | UI only |
| Build mode on touch | Ghost follows the player; docked panel with 52 px buttons | Precise placement on a phone is untested; no drag-to-aim | Drag on the ground to aim the ghost, and haptic snap | P1 | Device testing |
| Roof/build icons | Generated `b_*` icons | Roof and some food icons are rough placeholders | Redraw roof, thatch, food and bed icons in the generator | P2 | `tools/art/phase3_gen.py` |
| Stairs and upper floors | Ramp collider at about 34° under the stairs | Steep, and only straight stairs; upper floors not covered by the demo | Gentler stairs (2-cell run), landing pieces, an upper-floor walkthrough test | P2 | Construction rules |
| Crop visuals | 5-stage atlas, billboard MultiMesh | No wilting or dry visual on crops (soil only); no watering FX | Watering splash, dry-crop tint, harvest pop | P3 | Art and FX |
| Fishing feel | Tension/progress meter, bobber, line | No fish shadow and no per-fish behaviour patterns | Fish "personality" curves and a splash/catch animation | P2 | Art (fish silhouette) |
| Audio | Phase 3 reuses existing sounds (craft, chop, splash) | No dedicated sounds for hoe, watering, reel, sizzle, furnace, door or rain | Synthesise them in `tools/audio/audio_gen.py` | P2 | Audio generator |
| Rain ambience | Visual particles, dimming, farm watering | No rain loop or thunder | Rain loop, and a heavy-rain variant | P2 | Audio |
| Mine | One handcrafted level; enemies from layout spots | No depth progression, cave-ins or minecart; lighting is basic | More levels via LAYOUT arrays, ore veins by depth | P2 | Layout data, enemy variants |
| Production UI | Queue, fuel, output, collect all | No "repeat"/"craft N"; no station progress indicator in the world | Craft ×N, and a smoke/glow FX when working | P3 | FX |
| NPC hooks | WorldSimulation and records are ready | No NPCs, shops or economy | Phase 4 | P2 | Design |
| Offline progress | Implemented, off by default | No UI toggle | Settings toggle, capped at 72 h | P3 | UI |
| Building damage | `damage()`/repair exist | Nothing damages buildings yet | Enemy raids or weather damage (optional) | P3 | Design |
| Draw calls at home | About 335–355 draws at a built house with stations on llvmpipe (High) | Each built piece is its own set of meshes | Merge static pieces per cell into one mesh after placement; MultiMesh repeated furniture | P1 | Construction code |
| Web build size | All generated textures are included | Larger download with Phase 3 textures | Compress textures for web, lazy-load the mine | P3 | Export settings |
