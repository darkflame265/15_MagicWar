# Imperial Road first playable art pass

User explicitly requested use of the received draft images after being informed of the missing reference-based production approval. This is provisional runtime art, not a formal art-gate approval. Original six PNGs and hashes remain in `.design/ai_art/inbox/imperial_road/receipt.json`. The original landscape contains horizon/sky and is retained as concept reference only. Ground is the actual 1600x896 reference-conditioned WanGP candidate from `imperial_road_ground_20261218_01`, technical inspection passed; final style/game review pending. Five received transparent props are alpha-cropped and uniformly sized to approximately 2x their largest world display size, packed once into one 2048x512 lossless WebP; seven placements. Ground is lossless WebP. Footprints are authored contact rectangles, not full sprite bounds. Both normal and practice use the same stage and shared background obstacle reveal/collision path. No enemies or rewards added.


## Current layout

`road_obstacles.json` is authoritative. Two temporary shield and timber lines use independent textures alongside the shared atlas. Do not restore the chopping tree or firewood pile. The legacy builder below now outputs an isolated draft only.

## Fortified road layout pass (historical)

The existing provisional ground and props are preserved. The layout uses the received road props and complete already-authored environment sprites from forest, village and gate assets (no newly generated structural artwork). The static ground retains the original dirt-to-cobblestone road, with small checkpoint yard patches and 433 cosmetic vegetation/ground details baked once. A single 2048x1792 lossless WebP atlas registers 98 revealable solid parts using the existing FormationCover and background obstacle paths. The central lane is deliberately open, with three defensive positions, palisades, stone walls, banners, guard posts, logistics props and woodland on both sides. No combat, enemy or reward changes. Rebuild via tools/build_imperial_road_layout.py. Composition preview reviewed; live gameplay visual/FPS acceptance remains pending.

Technical verification: Godot headless import succeeded; Engine 6 content contract passed; expedition_prototype_test.gd with --dev-maps passed 256/256, including matching collision/reveal parts, clear central route and stage transitions.
