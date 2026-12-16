# Biomes

Geography.BIOMES stores the name, ground colour, tall and low vegetation, resource definition, enemy archetype, broker and canopy count. Keep the corresponding Frontier.IDS and NAMES indices stable. Adjust the spatial classifier and save validation bounds together. Use a permanent event ID for every new discovery.

WeatherSystem.local_kind applies climate on top of the saved forecast. Frostpeak precipitation is snow. Mistfen adds fog and Sunscar suppresses showers. Farm hydration still follows the shared simulation forecast. Adjust plant colouring via climate in pixel_sprite.gdshader. A biome's resources must not depend on a graphics setting.
