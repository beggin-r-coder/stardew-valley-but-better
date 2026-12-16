# Streaming and diagnostics

Frontier prioritizes the current cell and then Chebyshev rings. Low keeps up to nine cells, other presets up to 25. There are at most two outstanding jobs. The main thread reaps completed jobs and discards stale results after travel. The integration budget is soft (2 ms Low, 3.5 ms otherwise). A single job may exceed it. Direct travel and cold loads synchronously ensure the landing cell. Web falls back to one synchronous prefetch per frame.

Use the performance overlay for seed, cell, live and pending counts and longest integration. Compare with the stress probe on an otherwise idle machine. Timings for 64 forced jumps include cold generation. They are not normal walk frame timings.
