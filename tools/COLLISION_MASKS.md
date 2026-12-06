# MagicWar ground collision masks

## Open the editor

Double-click `tools/open_collision_editor.bat`, or run `python tools/collision_editor.py` from the project root. Python, Pillow and Tkinter are required.

- Select a village or entrance sprite type.
- Drag a vertex; click near an edge to insert a vertex; right-click a vertex to remove it.
- Estimate from alpha offers a **proposal** based on the lower opaque part of the sprite. The slider changes the band depth. Inspect hidden rear corners manually before saving.
- Save writes only the selected tile of its collision PNG atlas. Reload saved mask discards unsaved changes. The shape is convex and simplified for collision performance; the editor preview and runtime bitmap contour may differ by a few source pixels.
- Godot reimports the PNG after saving. Restart the game (F5) to rebuild footprints. F9: orange = terrain footprint; cyan = default player-center clearance (18 world units). Other body sizes can have different clearance.

## Asset contract

`village_buildings_collision.png` has the same 3072x1024 atlas layout as `village_buildings.webp` (3 cells, 1024px each). `village_props_collision.png` has the same 1024x512 layout as `village_props.webp` (8 cells, 256px each). White opaque pixels mark ground footprint; transparent pixels do not. Shadows, roofs and empty padding do not represent terrain. The first masks were calibrated from visible contact points, clipped to opaque sprite pixels, with rear corners inferred from the visible wall directions. Hidden 3D geometry cannot be recovered exactly from a single 2D sprite.

VillageA extracts normalized convex polygons once using Godot BitMap, simplifies them, and transforms them using the exact sprite draw rect. All repeated assets use the same mask; movement, projectile edges, blink landing and AI routing use that footprint. Keep the atlas dimensions and cell layout consistent when replacing sprites. For other maps/assets, supply their own masks and register them with the same footprint system.

Run `python tools/collision_editor.py --validate` to validate atlas dimensions and nonempty convex cells.

The village entrance uses `entrance_structures.webp` and `entrance_structures_collision.png` in `art/environment/village_entrance/`. These 2304x1536 atlases have five 768px cells in three columns for the two palisade variants, end post, stable rail and cottage. The structure masks mark the ground line of the fence and the base of the posts and building.

The Village A cooking hearth uses art/environment/village_a/cooking_hearth_collision.png (256x256) and is editable as the Cooking hearth group. Only the lower stone footprint is solid; the vegetable plot, basket and firewood are ground art.

Village A extension: village_buildings_extra.webp and village_buildings_extra_collision.png use three 1024px cells (stone storehouse, farm cottage, shed), editable through the same tool. Rebaking recreates the default masks.

The entrance roadside stall uses its own 768x768 sprite and collision mask in `art/environment/village_entrance/`. The mask covers the ground between the posts. The cloth canopy only affects rendering and occlusion.

The Lord's Gate approach uses a 768x768 low-wall mask in `art/environment/lord_gate/`. The permanent gatehouse wings and movable portcullis are aligned with the opening coordinates in `battlefield/lord_gate.gd`.

The entrance stable uses entrance_stable.webp and entrance_stable_collision.png (768x768) in village_entrance. The convex ground footprint treats the furnished interior as a non-walkable static prop; the roof overhang and decorative ground fringe do not block movement. Rear corners are inferred from the painting.

Entrance-only replacement assets: entrance_thatched_house (768x768), entrance_haystack and entrance_haybale (384x384 each) have independent masks under village_entrance. Ground contact is inferred from painted bases and fences; loose work straw and carried bundles remain non-solid.
