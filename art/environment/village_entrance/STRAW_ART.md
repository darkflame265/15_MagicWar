# Entrance thatched house and straw replacements

The user's four previously generated independent RGBA paintings (each
1254x1254) were reused rather than regenerated. Transfer ZIP SHA256:
ed67df35ae6d18ef93325ac1f34dbada723a1446fd6f7386ef8478522e2d772d.
Five runtime WebP textures were converted with exact RGBA verification.

Reference review using actual installed art:
- entrance_stable.webp: warm thatch lighting, wood grain, oblique view.
- village_a/village_buildings.webp cell 1: house proportions, roof and
  wall placement, original world scale.
- village_a/village_props.webp cell 6: hay prop size and ground contact.
- prior hay_work_pile and hay_work_bundle: existing work/cargo role.

The image generator's internal reference binding was not independently
verified. Actual candidate comparisons at the existing world draw sizes
and Godot 1280x720 rendering were checked before commit.

The house is mirrored to match the stable and fitted to its original
230x208 draw rectangle at (996,575); two large hay props retain their
original draw rectangles (1125,567 / 92x65; 936,635 /
96x68). The bale moved 18 world pixels right to clear the worker contact. The cone and tied bale differ in silhouette. The loose work
pile and carried bundle use higher-resolution art at the existing draw
sizes and existing hand sockets. No new NPC or AI behavior was added.

Separate entrance-only masks trace the painted ground bases including
the house's short side fences. Hidden corners are inferred. Roofs and
decorative fringe are not intended as ground obstacles. The small work
pile and bundle remain non-solid. Shared Village A building/prop atlases
were preserved. Full 4K rendering was not separately verified.
