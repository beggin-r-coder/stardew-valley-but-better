# Trade and contracts

Each trading post and the provisioner maintain independent stock, demand, saturation and restock times. MerchantService rebuilds the local account when the shop opens, catches up elapsed hours and saves trades when the panel closes or the game saves. The original Willowbrook account remains separate. Post brokers reuse the profession catalog, reputation checks, transaction rules and price caps.

The provisioner travels from Greenwatch at 07 to Rimehold at 11, then back from 15 to 19. Frontier.route reconstructs the trip from world time. Only the nearby actor is instantiated. Rimehold gets a midday discount.

Register with Kael in Willowbrook. At a post, speak with the guild guide for a regional survey. Each biome can add one offer per board rotation. Frontier.offer_survey uses the guild's existing exploration family. Use stable biome IDs in data/phase4/contracts.json for additional rotating surveys. Test acceptance, reaching the target and claiming once.
