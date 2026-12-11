# Engine 6 resident rendering optimization — Village A first

2026-12-11; base 8d2587f. Priorities 1–4 and intermediate measurement. Target is actual Village A FPS, reuse only where relevant. No AI/gameplay, map geometry, art asset files or native DLL changes.

## 1. Attribution and algorithm

Same frozen village state: baseline337 calls, no rings287, rings only308 (body hidden), body atlas334, ring+body atlas281. Independent masks not additive due to renderer batching. Actual reduction56 calls (16.6%). The renderer now batches compatible texture commands in their existing order; no global texture sort or cross-depth reorder. Preserve original per-resident display order, player after residents in a depth group, continuous position interpolation, attack/notice state, hit tint, shelter and animation timing.

ui/combat/resident_render_atlas.gd: shared runtime ImageTexture of eight original body sheets and polygonal ring rasters for authored radii14/16. Best-fit shelves 4096x3072 RGBA, 50,331,648 bytes (48MiB), down from prototype65,011,712. Source pixels copied at original resolution; no generated replacement character art. Ring raster uses original 12 points per half, radius, 2.6 width, color/gap and flatten; antialiasing/caps differ slightly from original draw_arc. Build at first eligible map entry, measured60.047ms, not in active-frame loop. Retain one page across stage switches; release with arena. Unknown radius or unsuccessful atlas uses original ring/body fallback. Headless path does not allocate runtime atlas. Existing render API unchanged for nonretained paths.

ui/combat/village_depth_layer.gd: reuse per-depth counters and occupancy buffers rather than allocating slices per frame; loop authored order, move node only as needed. Pose signature uses facing sign/threshold, discrete walking animation, hit flash, job/state and exact dynamic attack/notice data including simulation clock. Dynamic unchanged pose no longer redraws on every render of the same tick. Continuous transforms remain full-rate. Old implementation/modes kept as diagnostic switches. Normal active retained Village A and entrance use the same implementation and atlas; forest, gate, courtyard, hall and duel retain their existing renderer. No arbitrary extra work on simple maps. Preparation/settle still original.

## 2. Measured results

RTX3060Ti, GL compatibility, 2560x1440, VSync off uncapped. Prototype frozen9 + active5, 51/51. Prototype active control423.12/423.27, cache448.01, atlas537.76/505.53 FPS. Final frozen8 + active12, 95/95; 7 seconds measured after 2s warmup per village sample, 540 ticks incl warmup, durable HP, 41 units, same schedule; 5s others except6s boss. Final control B and both optimized starting checksums match, all end checksums differ due to existing time-dependent routing. No strict matched full trace or human gameplay FPS claim.

| Final sample | FPS | P99 ms | Max ms |
|---|---:|---:|---:|
| Village control A | 434.24 | 4.787 | 8.090 |
| Village cache only | 455.85 | 4.770 | 8.199 |
| Village atlas A | 538.37 | 4.224 | 6.357 |
| Village atlas B | 547.15 | 3.874 | 7.374 |
| Village control B | 441.78 | 4.585 | 7.197 |
| Entrance | 727.37 | 2.705 | 5.853 |
| Forest | 614.49 | 2.756 | 5.653 |
| Gate | 773.19 | 2.172 | 3.001 |
| Courtyard | 806.06 | 2.079 | 2.737 |
| Hall | 795.91 | 2.500 | 3.799 |
| Boss 1 | 546.00 | 4.264 | 6.693 |
| Boss 2 | 537.28 | 4.535 | 8.010 |

Village arithmetic mean controls438.01 -> atlas542.76 FPS (+23.9%); average P99 4.686 ->4.049ms. Renderer CPU1.030 ->0.762ms, process0.421 ->0.372ms, actor prep0.131 ->0.084ms, actor draw0.0613 ->0.0045ms normalized per render frame. Prop prep ~0.193ms unchanged, next main target. Zero >16.67ms all final samples; zero legacy AI ticks. Other maps are coverage, not controlled speedup claims. Frozen cache original pixels exactly identical; final body atlas34 pixels different by1; ring+body1405/3,686,400 pixels different, 833>10, 143>25, max96 localized at ring edges. Repeated optimized image identical. Entrance71 pixels differ by1 max. Inspected enlarged prototype crop; color/shape remains similar, ring raster differs from original antialias/caps. Do not claim pixel-exact rings. 600FPS remains unmet (current mean542.76 needs about0.176ms further reduction to1.667ms).

## 3. Regression and release

Ten light suites pass; live profile hashes/mtime unchanged. Twelve additional suites pass (depth5937, partition783, common scenery4692, campaign503, lifecycle33, visual feedback104, HUD74, recruitment81, transition100, civilian life/melee, scripted input). First normal-HP automatic route clears six maps then loses boss at HP58, 29 checks pass. Retry clears all seven, boss HP0 and player HP9, 33 checks pass, legacy dispatcher0, boss reward once. Do not interpret controller victory as guaranteed or certify human difficulty. Transition control/control route variance remains. New clean export build/engine6_resident_20261211, previous releases untouched, default headless startup and 200-unit native courtyard profile pass. Package contains atlas script, no tests/reports/build files, source DLL SHA unchanged. Packaged GUI and manual quality not verified.

## 4. Next priorities

5–6: actual ordered prop texture/mesh batching and cached occlusion descriptors, after separate profiling of static/dynamic prop costs; preserve depth and opacity, do not confuse node merging with draw-call reduction. Use current village atlas result as performance baseline and repeat A/B/B/A. 7: prepare/settle reuse with exact work socket/cargo/notice transitions; 8: reassess bottleneck; 9–11: measured resident resist/path/HUD only if useful; 12–14: common reuse, regression, final baseline and release. Avoid wholesale rewrite of already-fast C++ combat.

Evidence report/engine6_evidence/engine6_resident_render.json; logs resident_render_profile.log, resident_render_final.log, resident_reg_*.log, resident_clean_*.log under performance_reports/quiet. Captures performance_reports/resident_render_visual. Reproduce test engine6_resident_render_profile.gd -- --dev-maps --final via quiet runner GL GUI.
