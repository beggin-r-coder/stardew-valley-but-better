# Phase 5 audit

The only upstream head at the start of this pass was 7a3b1d0. It contained the Godot Phase 4 game, Willowbrook and an Old Mine, but no Phase 5 generator. The authored height field is sampled at half-metre intervals. Its southern wall and decorative backdrop blocked travel. The old mine occupies (160, -30, 0) and the village and its interiors use x ≥ 300. Keep new surface x below 144 to leave those coordinate spaces isolated.

Existing systems worth preserving include PixelRig, PixelProps, WorldSimulation, MerchantService, quests, encounters and SaveService. The test entry points are tests/run_tests.tscn and tests/smoke/frontier_probe.tscn. The latter starts a new game, so use a disposable data directory.
