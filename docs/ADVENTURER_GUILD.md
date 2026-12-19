# Adventurers' Guild

## Registration and ranks (`data/phase4/guild.json`)
- **Registration**: talk to Kael, then choose "Register" (fee 20 gold; level 1 or higher). The guild-master dialogue's `register_guild` action calls `GuildService.register(wallet)`, which is all-or-nothing.
- **Ranks**:

  | Rank | Points from |
  |---|---|
  | Bronze | 0 |
  | Iron | 100 |
  | Silver | 300 |
  | Gold | 700 |
  | Platinum | 1300 |
  | Mythril | 2200 |

- Rank-ups fire `rank_up` once. Higher ranks unlock higher-tier contract targets (`min_rank`).

## Contracts (`data/phase4/contracts.json`)
- **Families**: `hunt` (defeat; combat), `gather` (acquire), `fish`, `delivery` (deliver), `explore` (discover) and `craft`.
- **Targets** each have a `min_rank`, a count range, a per-unit gold range and points.
- **Generation is deterministic**:
  - the seed is `hash("seed:board_index")`;
  - families are picked by weight, with no duplicate family/target on one board;
  - the board holds 3–6 contracts, growing with rank;
  - the same save always produces the same boards.
- **Refresh**: the board refreshes every morning at 06:00 through `WorldSimulation`. Contracts expire after `expiry_hours` (72).
- **Holding contracts**: up to 3 at once. Abandoning one costs 5 guild points.
- **Progress** comes from `GameEvents` facts. Only **the player's own kills** count (`by_player`); guard kills and environmental deaths don't.
- **Claiming**:
  - `Civilization.claim_contract` checks READY (delivery contracts check and remove the items atomically);
  - it pays gold and guild points **once**, plus +4 Willowbrook reputation;
  - a second claim is refused.
- **Non-combat contracts** (gather, fish, delivery, explore, craft) let non-fighters progress too.

## Regional contracts
Southreach targets join the board as the player's rank grows:
- **Hunts** (Iron): Rime Wardens, Bog Lanterns and Tide Pearls. (Silver): Dune Tusks and Star Wisps.
- **Explore**: the Golden Meadows (Bronze), Mistfen, Silvercoast and Sunscar (Iron) and the Astral Grove (Silver). Explore contracts count a visit (`reach`), so a region found earlier can still be the target.

## Weekly commission (`guild.json` → `weekly`)
- One commission each week (`day // 7`), picked from the templates the player's rank allows. The pick is deterministic for the save seed and the week, so a reload cannot reroll it.
- A commission has three parts, for example *Tide Watch*: walk the Silvercoast, crack 3 Tide Pearls and catch 4 fish. An empty target means "any".
- Parts progress from the same `GameEvents` facts as contracts once the player is registered. A commission doesn't take a contract slot.
- The reward is gold (capped by `weekly_cap`), guild points, items and +8 Willowbrook reputation, paid once from the board's Claim button. A finished commission that is not claimed waits past its week. The next week's commission is posted when it is claimed.

## UI
The board panel ("Adventurers' Guild — Contracts") shows:
- the player's contracts with Claim/Abandon and their progress;
- the board with Accept, the reward (gold and guild points) and the time left;
- the header: rank, points to the next rank, and how many contracts are held.

The **noticeboard** in the square opens the "notice" view: today's events, upcoming events, help wanted and overheard rumours.

## Verified
- **Demo**: registered; the board showed 3 contracts; accepted "Hunt: Forest Slimes ×6"; killed 6 slimes with the sword in the forest; claimed 33 gold and 18 points; a second claim was refused.
- **Unit tests**: deterministic boards, rank thresholds, expiry, the kill-ownership rule and the once-only claim.
