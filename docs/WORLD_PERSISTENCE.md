# Global save and regional deltas

The normal slot JSON contains world metadata, player data, construction, production, exploration and a manifest. Its sibling .json.regions directory contains immutable SHA-256-addressed JSON files. Each covers eight by eight cells. They store changes, caves and markets. Carry both the directory and the primary and backup manifests when copying a save.

SaveService writes and verifies changed blobs before rotating the manifest. Matching blobs are reused. Obsolete blobs are removed only when neither valid manifest references them. Load checks hashes and holds encoded data until Frontier.hydrate decodes the relevant region. This defers decoding, while checksum validation still reads all referenced files. The 4 MiB cap applies separately to the manifest and each blob. Earlier inline data loads through the same code.

For a new deviation use a stable prefix and cell key. Add capture and apply hooks and ensure SaveService.region_for groups it correctly. Test changes through eviction, repeated loads, backup recovery and mobile suspension. The existing focus-loss and pause save hooks remain enabled for mobile and Web.
