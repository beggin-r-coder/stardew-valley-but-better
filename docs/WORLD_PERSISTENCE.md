# Persistence

Frontier.snapshot stores the generator version, seed, width, explored cells, post unlocks, waypoint, shaft, cave deposits and changed surface objects. A missing frontier block selects seed 1729 with a 512 m surface. The world data is part of the existing atomic JSON save. Independently sharded files are not implemented.

For a new persistent object provide get_save_state and apply_save_state, add capture and restore handlers, and store only deviations from its generated state. Test eviction, backup recovery and repeat loads. Keep the 4 MiB save limit in mind.
