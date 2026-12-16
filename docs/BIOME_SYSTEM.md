# Biome catalog

Each data/biomes/*.tres entry uses BiomeDefinition. It supplies colors, broker, post name, vegetation, resource and encounter IDs, wildlife, ambience, difficulty and forecast mapping. The five forecast indices represent clear, cloudy, light rain, heavy rain and fog. The same mapping drives farm hydration even when the player is far away. Temperature and moisture ranges supply inspector summaries. Noise fields drive classification.

Keep the Geography.BIOMES order stable. To extend it, add the resource and a selection rule, extend the ore, regional demand, palette and climate shader mappings and update the save validator. The first seven entries are part of the shipped format. Keep a road to each climate. The story route takes priority near the pass. If a rare biome lacks a trading post, guarantee_regions reserves a secondary crossroads away from the story route. Test different seeds at all three widths.
