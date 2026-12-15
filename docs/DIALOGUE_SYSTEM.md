# Dialogue system

## Data
There is one graph per NPC in `data/phase4/dialogue/<npc>.json`:

```json
{"entries": [{"if": {"first_meeting": true}, "node": "first"}, {"if": {"tier_min": 2}, "node": "friend"}, {"node": "greet"}],
 "nodes": {"first": {"text": "Hey there! ...", "choices": [{"text": "Any tips?", "next": "tips"}, {"text": "Bye.", "next": null}]},
           "tips": {"text": "...", "do": [{"rumor": "r_silverfin"}]}}}
```

- **entries**: the first entry whose `if` holds picks the opening node.
- **nodes**:
  - `text` supports the placeholders `{player} {npc} {settlement} {gold} {tier}`;
  - `choices` are filtered by their own `if`;
  - `next` names the next node (or `null`, which shows the standard menu);
  - `do` runs actions.
- **Conditions** (`Civilization.check`):
  - `first_meeting`, `event`, `no_event`, `weather`, `time` [from, to];
  - `tier_min`, `rep_min`, `guild`, `rank_min`, `gold_min`, `level`;
  - `quests` (completed), `quest_completed`, `quest_active`, `has_item`, `not`.
- **Actions** (`run_action`): `register_guild`, `gold`, `reputation`, `relationship`, `rumor`, `accept_quest`.

All graphs are validated at load (`CivData.errors`), and the tests fail on any error: unknown node, dangling `next`, unknown condition or unknown action.

## Standard menu
After the graph, `Civilization.npc_options(npc)` builds the menu from data. Each item has `enabled` and a visible `reason` when disabled:
- **Hand in** (one per quest of this NPC; disabled with "Not finished yet");
- **Ask about work** (quest offers);
- **Trade** (merchants; "Shop closed" for Niko outside his visit);
- **Services** (with prices; "free" for an already-paid room);
- **Repair**, **Contracts** (guild master; "Register first");
- **Collect held rewards**;
- **Give a gift** ("Rowan already had a gift today");
- **Goodbye**.

## UI (`scripts/ui/civ/dialogue_box.gd`)
- Layout: portrait (a crop of the NPC's own sprite with a palette-swap shader), name tab, title, typewriter text, numbered choices.
- Text speed: Slow, Normal, Fast or Instant. Tap the button to cycle; the setting persists for the session.
- Input:
  - **Touch**: tap anywhere to finish the line, tap a choice to pick it;
  - **Keyboard**: E or Enter advances, 1–9 picks, Esc closes.
- Skip: any advance completes the current line first; the next advance moves on.
- The box opens near the bottom and grows upward with many choices, so it never covers the hotbar.
- Opening a conversation:
  - gives the daily talk bonus once per NPC per day;
  - emits `GameEvents.talked` (talk objectives);
  - makes the NPC stop and face the player until the box closes.
