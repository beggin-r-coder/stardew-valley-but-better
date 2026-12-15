# Phase 4 how-to guides

All Phase 4 content is JSON in `data/phase4/`, loaded and validated by `CivData`.
After any edit, run the unit tests: a content error (unknown id, dangling dialogue node, bad condition) fails `test_content_valid` with the file and field named.

```bash
godot --headless --path . res://tests/run_tests.tscn
```

## Add an NPC
1. In `npcs.json`, add an entry with:
   - `id`, `name`, `title`, `occupation`;
   - `body` (`elder`, `guard`, `villager` or `worker`) and `palette` (5 materials × 5 tones, in the order skin, hair, shirt, trousers, accent);
   - `faction`, `home` (an anchor), `traits`, `gifts`, `barks`, `schedule`;
   - optionally `merchant` and `services`.
2. Add the id to `settlements.json` → `npcs`.
3. Create `dialogue/<id>.json` (see "Add dialogue").
4. Add the anchors the schedule uses to the area in `village_willowbrook.json` → `areas.<area>.anchors`.

`NPCManager` creates exactly one villager for the id. No scene or sprite work is needed, unless you want a new body (run `tools/art/npc_gen.py`).

## Add an occupation
`occupation` is free text used by the code in three places:
- `guild_master` gets the "Contracts" menu item;
- `guard` patrols, strikes hostiles and doesn't flee;
- `guard` and `travelling_merchant` skip event gatherings.

A new occupation with no special behaviour needs nothing else. For behaviour, branch on `def.occupation` in `NPCManager._think` (movement) or `Civilization.npc_options` (menu items), and add a unit test.

## Add or change a schedule
- Add an entry to the NPC's `schedule` (fields are in `NPC_SCHEDULE_SYSTEM.md`).
- Rules:
  - give outdoor entries an `alt` indoor anchor for rain;
  - use `priority` with `if` for special days (`{"event": "market_day"}`);
  - `talk: false` blocks conversation.
- Check: `test_schedules` and F3 → Phase 4 → "Print schedules".

## Add a settlement
1. Add an entry to `settlements.json`.
2. Create a layout file in the `village_willowbrook.json` format.
3. Today `Civilization` builds one `VillageArea` from `CivData.village`. Supporting several means making `village` a dictionary keyed by settlement and giving each its own origin. The area, door, nav, NPC and reputation code already take ids. This is listed in the backlog.

## Add a merchant
1. In `merchants.json`, add `id`, `name`, `npc`, `sell_markup` (≥ 1.1), `buy_ratio` (≤ 0.6) and what it buys (`buys_categories`, `buys_tags`, `buys_items`), plus `stock`.
2. Set `"merchant": "<id>"` on the NPC.
3. Check that `test_no_buy_resell_profit` still passes.

## Add shop inventory
- Add `{"item": "<id>", "base": n, "max": n, "restock_per_day": n}` to a merchant's `stock`.
- Optionally lock it with `min_rep` or `min_rel`.
- The item needs a value: either in its `.tres` file or in `item_values.json`.

## Add dialogue
- In `dialogue/<npc>.json`:
  - `entries` (the first matching `if` picks the opening node);
  - `nodes` with `text`, optional `choices` (`text`, `next`, `if`, `do`), `next` and `do`.
- Conditions and actions are listed in `DIALOGUE_SYSTEM.md`. `next: null` returns to the standard menu.

## Add gift preferences
- Edit the NPC's `gifts`: `loved`, `liked`, `disliked` (item ids) and `liked_tags`, `disliked_tags`. Anything else is neutral.
- Points and limits are in `gifts.json`.

## Add a quest
1. In `quests.json`, add:
   - `id`, `title`, `category` (`main`, `side` or `guild`), `giver`, optional `turn_in`;
   - `requires`;
   - `summary`, `offer`, `progress`, `complete`;
   - `objectives` (`type`, `target`, `count`, `text`);
   - `rewards` (`gold`, `xp`, `items` [[id, n]], `reputation`, `relationship` {npc: n}, `guild_points`, `unlock_blueprint`, `rumor`);
   - optional `time_limit_h`.
2. The giver offers it automatically once the requirements hold.

## Add an objective type
1. Add the name to `QuestDefinition.OBJECTIVE_TYPES`.
2. Add `"<type>": ["<fact kind>", ...]` to `QuestService.OBJECTIVE_EVENTS`.
3. If the fact is new:
   - add a signal and helper to `GameEvents`;
   - emit it once from the gameplay code;
   - forward it in `Civilization._connect_facts` with `_on_fact("<kind>", id, qty)`.
4. Guild contracts with that `objective` work automatically.
5. Add a test that emits the fact and checks progress.

## Add a contract
- Add a family to `contracts.json` (`kind`, `title` with `%s`, `objective`, `combat`, `weight`, `expiry_hours`, `targets`), or add a target to an existing family (`target`, `label`, `min_rank`, `count` [min, max], `gold_each` [min, max], `points`).
- The board picks from it deterministically.

## Add an event
- Add an entry to `events.json`:
  - `id`, `name`, `banner`, `priority`, `description`;
  - `trigger` (`every_days` with `offset`, or `chance` with `min_day`; `start`/`end` hours; optional `weather`);
  - `effects` (`buy_mult`, `sell_mult`, `buy_mult_items`, `sell_mult_items`, `sell_mult_tags`, `gather_at`, `npc_activity`, `merchant`);
  - `join_reputation`, `join_relationship`.
- Joining is code-defined per event (`Civilization._join_event` callers). A new event with only price or crowd effects needs no code.

## Add a service
- Add an entry to `services.json` (`id`, `kind`, `name`, `npc`, `price`, `description`, `params`) and list it in the NPC's `services`.
- Existing kinds: `repair`, `meal` (`params.item`), `room`, `rumor`, `blueprint` (`params.buildable`).
- A new kind needs a branch in `Civilization.service_block_reason` and `use_service`. Keep the order: check everything, then pay, then apply the effect.

## Add a rumour
- Add `{"id", "text", "source": "tavern", "reveals": "<location id>"?, "if": {...}?}` to `rumors.json`.
- Lyra sells unknown rumours in order. Dialogue can grant one with `{"rumor": "<id>"}`, and quest rewards with `"rumor"`.
