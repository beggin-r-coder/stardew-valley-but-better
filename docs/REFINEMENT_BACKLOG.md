# Refinement backlog (after Phase 4)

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
| Offline progress | Implemented, off by default | No UI toggle | Settings toggle, capped at 72 h | P3 | UI |
| Building damage | `damage()`/repair exist | Nothing damages buildings yet | Enemy raids or weather damage (optional) | P3 | Design |
| Draw calls at home | About 335–355 draws at a built house with stations on llvmpipe (High) | Each built piece is its own set of meshes | Merge static pieces per cell into one mesh after placement; MultiMesh repeated furniture | P1 | Construction code |
| Web build size | All generated textures are included | Larger download with Phase 3 textures | Compress textures for web, lazy-load the mine | P3 | Export settings |

## Phase 4 additions
| Feature | State | Limitation | Improvement | Pri | Assets / deps |
|---|---|---|---|---|---|
| NPC animations | 8 animations on 4 shared bodies | No run, emotes, gestures or guard combat set (strikes reuse `chop`) | Emote set (wave, laugh, shrug), and guard attack/hurt | P2 | `npc_gen.py` |
| Portraits | Runtime crop of the sprite head | No expressions; low detail | Painted 96 px portraits with 3 expressions per NPC | P2 | Art |
| Voices and village audio | Shared UI sounds | No voice blips, shop, crowd or event ambience | Per-NPC voice blip pitch, market crowd loop, festival music | P2 | `audio_gen.py` |
| Navigation | Authored AStar3D lane graph per area | NPCs follow lanes only; no local avoidance (they "ghost" through each other after a polite wait) | Simple steering/avoidance, plus more lane points in plazas | P2 | Code |
| Signs | Label3D text | Not painted; Label3D cost on mobile is unmeasured | Painted sign boards in the texture generator | P3 | Art |
| Economy balance | Tuned on the scripted demo only | No long-session data; farming versus fishing income is unmeasured | Play-test sessions with the ledger (`debug economy`), then tune `item_values.json` | P1 | Play-testing |
| Dialogue content | About 6 nodes per NPC | Short, repeats after a few days | More conditional lines (seasons, quest-aware), and heart events at tiers 2 and 4 | P2 | Writing |
| Quest markers | `!`/`?` Label3D over villagers, journal toggle | No minimap arrows or off-screen indicator | Edge-of-screen arrow towards the tracked quest's NPC | P3 | UI |
| Map | Schematic region and street map in the journal | Not a painted map; no fog of war | Painted parchment map with fog revealed by discovery | P3 | Art |
| Settlements | One village | Only one settlement and one travelling merchant | Second settlement from the same layout format (Phase 5+) | P3 | Layout data |
| Tavern room sleep | Uses the normal sleep path | No room interior or bed scene upstairs; the fade covers it | Upstairs room interior | P3 | Layout data |
| Touch UI | 44–54 px buttons, tap-anywhere dialogue | Not tested on a device | Device pass for every Phase 4 panel | P1 | Device access |

## Southreach

The 64-jump probe measured integrations longer than the soft budget. Profile the collision, MultiMesh and content stages separately on target phones. Split far scenery from near interactions, limit initial warm-up, and add directional prefetch. Diagnose Godot shutdown resource reports with --verbose. Test the web fallback and long sessions on hardware. Extend regional weather to farm hydration. Add independent trader designs, cavern layouts, distinct regional enemies and a wider variety of mountain and desert landmarks. Test atlas legibility at 2048 m and add pinch zoom.
