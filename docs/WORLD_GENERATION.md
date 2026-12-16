# World generation v1

Choose 512, 1024 or 2048 metres in New Journey. Blank selects a random seed, text is hashed and decimal inputs are read as integers. The Atlas reports the resolved number. The surface covers [144 − width, 144) by [38, 38 + width). The east edge leaves room for existing interior scenes.

Geography.generate uses global heights and a fresh RNG seeded by version, world seed and cell. Do not consume its sequence for transient effects. Version changes that move deposits require migration or retention of the old generator. Update menu choices, restore and SaveService together for additional widths. Chunk length is fixed in this version. Changing it requires rebuilding the sampling grid and migrating persistent IDs.
