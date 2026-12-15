# RPG progression

## Stats (`CharacterStats`, `scripts/combat/character_stats.gd`)
Both the player and enemies use `CharacterStats`. Stats are **recomputed from
scratch** from `base_*` values plus every modifier source, so a bonus can never be
applied twice. Equipping, levelling, loading and re-applying are all idempotent.

| Stat | Base (player) | Used by |
|---|---|---|
| `max_health` | 100 | Health bar, healing cap |
| `max_stamina` | 100 | Attacks, heavy attacks, dodge, sprint |
| `attack` | 0 | Added to every hit (`DamageCalculator`) |
| `defense` | 0 | `damage × 20 / (20 + defense)` |
| `speed` | 1.0 | Movement multiplier (clamped 0.3–2.0) |
| `crit_chance` | 5 % | Crit hits deal ×1.6 |
| `gather_power` | 1.0 | Strike damage on trees, rocks and ore |

* **Modifier sources:** `level`, `equip_main_hand`, `equip_head`, `equip_body`, `equip_accessory`.
* **Max changes:** raising a maximum raises the current value by the same amount; lowering one clamps the current value.
* **Stamina regen:** 22/s, after a 0.8 s delay following any spend.
* **Signals:** `health_changed`, `stamina_changed`, `damaged`, `died`, `stats_recomputed`. The HUD listens to these and never polls.

## Levels and XP (`Progression`, `ProgressionTable`)
Levels run from 1 to **10**.

XP needed to reach the next level:

| From level | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|
| XP | 60 | 110 | 170 | 240 | 330 | 440 | 570 | 720 | 900 |

The total to reach level 10 is 3,540 XP. Each level gained adds +10 max health, +6 max
stamina, +1 attack and +0.5 defense (modifier source `level`). On a level-up the
player gets a banner, a sound and a ring effect. Any XP beyond a threshold carries
over, multi-level gains work, and XP stops at level 10.

### XP sources
| Source | XP | Kind |
|---|---|---|
| Discover a location | 10–80 (the clearing pays 10, the corrupted grove 80) | once per location |
| Open the ruin cache | 60 | once |
| First craft of each recipe | 15 | once per recipe |
| Defeat a slime / boar / spirit | 12 / 35 / 70 (× zone difficulty) | repeatable, anti-farm |
| Chop / mine / gather | 4 / 4 / 2 | repeatable, anti-farm |

### Anti-farming
* **One-time rewards** are keyed (for example `discover_<id>`, `craft_<recipe>`, `cache_<id>`) and remembered in the save. They pay once per character, however often the player returns.
* **Repeatable rewards** are counted per key (`kill_forest_slime`, `gather_young_tree`, …):
  * The first 6 events pay in full.
  * Each further event pays 25 % less: 75 %, 50 %, 25 %, then nothing.
  * Each key's count recovers by one event every 45 s.
  * Farming one respawning spot therefore dries up, while playing normally across different activities is unaffected.

## Equipment (`Equipment`, `scripts/rpg/equipment.gd`)
Slots are **Main hand, Head, Body and Accessory**. These are the only slots any item
uses: there is no off-hand, because every weapon is one-handed and shields are out
of scope, so the UI shows no dead slots.

| Item | Slot | Bonuses | Level |
|---|---|---|---|
| Wooden / Stone / Iron Sword | Main hand | Weapon damage 7 / 11 / 17 (iron +5 % crit) | 1 / 2 / 4 |
| Wooden / Stone Axe, Stone Pickaxe | Main hand | Weapon damage 6 / 10 / 7; still work as tools | 1 / 2 / 1 |
| Hide Cap | Head | +2 defense | 1 |
| Hide Vest | Body | +4 defense, +15 max health | 2 |
| Spirit Charm | Accessory | +8 % crit, +2 attack, +10 max stamina | 3 |

* **Transactions.** Equipping moves the item out of the bag, and the previous item goes back in. If the bag cannot take it back, the swap is rolled back. Unequipping into a full bag is refused with "Inventory full", so items are never lost or duplicated.
* **Requirements.** Level requirements are checked when equipping. A rejected item stays in the bag.
* **Tools.** Tools work while equipped *or* carried (`Player.has_tool`).
* **UI.** *Bag & gear* (Tab, or the bag button) shows an Equipment column: each slot, the item and its icon, and live stats (level, health, stamina, attack with the weapon's share, defense, crit, gathering). Select a bag item and press **Equip**, or tap a slot and press **Unequip**. The details pane lists each item's bonuses and requirements. Every control is a large button, so it works by touch and by mouse.
* **Hotbar.** Selecting an equippable item on the hotbar and pressing *Use* also equips it.
* **Saving.** Equipment is saved as `slot -> item id`. On load, unknown ids, unknown slots and items in the wrong slot are dropped, and bonuses are re-applied once.

## Recipes (Phase 2)
| Recipe | Ingredients | Where |
|---|---|---|
| Wooden Axe | 3 wood, 2 fibre | Hand |
| Wooden Sword | 4 wood, 2 fibre | Hand |
| Rope | 3 fibre | Hand |
| Campfire Kit | 3 wood, 4 stone | Hand |
| Healing Potion (60 HP) | 2 herbs, 1 slime gel, 1 berries | Hand |
| Hide Cap | 1 boar hide, 2 fibre | Hand |
| Planks ×3 | 2 wood | Workbench |
| Stone Pickaxe | 2 wood, 3 stone, 1 rope | Workbench |
| Stone Axe | 2 wood, 3 stone, 1 rope | Workbench |
| Stone Sword | 2 wood, 4 stone, 1 rope | Workbench |
| Hide Vest | 2 boar hide, 1 rope | Workbench |
| Storage Chest | 4 planks, 2 stone | Workbench |
| Spirit Charm | 3 spirit essence, 1 rope | Workbench |
| Iron Sword | 4 iron ore, 2 planks, 1 boar hide | Workbench |

## Loot (`LootTable`, `LootEntry`, `WorldDrop`)
* **Entries.** Each entry has `item`, `min_quantity`, `max_quantity`, `chance`, `guaranteed` and `condition`. Conditions are `night`, `day`, `first_kill` and `level>=N`. An unknown condition is never met (fail safe).
* **World drops.** Drops are spawned as `WorldDrop`s that pop out in an arc. They are picked up automatically: inside the 1.5 m pickup radius they are pulled to the player after a short delay.
  * A partial pickup takes only what fits; the rest stays on the ground.
  * Drops despawn after 4 minutes.
  * A latch prevents double collection.
* **Dead enemies.** Rewards are paid once at the moment of death. Hitting a corpse yields nothing.
* **Persistence.** World drops are not saved. Collect them before quitting.

## Death penalty
**Settings → Death penalty** offers None, Light (default; 10 % of each carried material stack) or Heavy (25 %).
* Stacks are rounded, and any stack of 5 or more loses at least one.
* Tools, weapons, equipment and consumables are never taken.
* The death screen says what was lost. *Rise again* respawns at the last rested campfire with 60 % health.

## Tests
`tests/phase2_tests.gd` (run by `tests/run_tests.tscn`) covers:
* the damage formula, crits, defense and minimum damage;
* knockback, hit arcs, attack phases and cancel windows, and the input buffer;
* weapon data and tiers;
* stats (damage, i-frames, death, revive, stamina delay, modifier idempotence);
* loot (guaranteed, chance distribution, conditions) and enemy loot data;
* levels and caps, one-time XP that persists, and anti-farming;
* equipment (equip, swap, level gate, full bag, persistence, invalid data);
* storage transfer conservation;
* save v1 to v2 migration, sanitising and the v2 round trip.
