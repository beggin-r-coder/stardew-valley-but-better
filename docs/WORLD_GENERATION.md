# Generator versions and configuration

Every new journey records a random world ID, creation timestamp, name, numeric seed, challenge, survival mode, size and generator revision. Seed and configuration determine geography independently of the ID and clock. Blank uses a random number, decimal input is limited to the exact JSON integer range and other text uses Godot's string hash. The Atlas shows the resolved seed.

New saves use version 2. The original version 1 terrain and placement sequence remain available for older saves. A pre-frontier save defaults to seed 1729 and 512 m. The surface extends from 144 − width to 144 on X and 38 to 38 + width on Z. Widths are 512, 1024 and 2048 metres.

Edit data/biomes/southreach.json for the versioned tuning values. Keep roads on the post grid and openings clear. Water follows the local terrain grid across cell boundaries. World coordinates, save validation, height grids and the Atlas depend on the 32 m cell size. Change these together for a new size. Freeze each shipped revision and migrate stable IDs before changing parameters. Verify procedural equivalence on each export platform. FastNoiseLite and floating point behavior have only been exercised here on Linux.
