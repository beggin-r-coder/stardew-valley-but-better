# Southreach

Game creates one Frontier under World after WorldSystems and UI setup. The baked region remains the home hub. Cross z=38 near x=0 on foot. Ordinary exploration never swaps scenes. Willowbrook and the Old Mine retain their existing travel interactions.

Geography is read-only during generation. Frontier owns jobs, live chunks, discoveries, regional shops and a single active cavern. PropBatch is shared with Willowbrook. TrailMap reads the same coordinates that drive physics and travel. Keep the character, simulation and inventory outside chunk roots. Never query physics or add nodes on a worker.
