# Retained shield impact fill and AA mesh geometry
Base 4b84aae. Normal development mode; serial quiet isolated builds/tests. GL Compatibility, RTX 3060 Ti, Godot 4.7.2 ed1daf0bf.

## Implementation
- Shared lazy ArrayMesh fill (6 vertices/4 triangles) and rim (42 vertices/36 triangles across center/left/right strips). Closed hex AA geometry follows installed Godot source width compensation and feather, including duplicated seam order. Source provenance and MIT notice in shield_impact_geometry.gd. Not a general-purpose stroke approximation. Fill and rim separate to preserve authored alpha and cell compositing. White/transparent vertex colors, dynamic RGB/alpha mesh modulation; enhanced arcs original CanvasItem AA.
- Native ShieldImpactRender::emit shares original age/delay/fade/tint/transform calculations. Mesh backend passes transforms in mesh commands, at most one canvas reset (lazy on first transform; no reset for entirely expired/empty input). Raise/purge/shatter/base, damage/collision/simulation unchanged. Common PlayerShield for player and lord. Original native polygon/script reference preserved. Default on for runtime hash prefix ed1daf0bf and GL Compatibility only, otherwise fallback; revalidate geometry/pixels on engine upgrade. Two shared meshes, not per actor/impact; memory delta not isolated.
- Canonical old native trace remains polygon reference, not actual mesh submission. New trace_shield_impact_meshes uses same MeshSink and diagnostic backend. 240 cases, 721/721 checks, 3268 cells and 578 arcs; commands 11538->7330, transforms4424->216. Dense 60-cell normal 192->121, enhanced204->133, transforms72->1. Logical commands not GPU draw calls.

## Matched active rendered validation
Two independent seeded boss trials; 480 physics ticks/phase, first30 excluded, 1800 render intervals/mode, alternating mode order. Both modes use retained overlay and native emitter; only mesh vs polygon changes. Within-pair checksum/HP/bullet count/clock parity. Peak531/876 both trials; cells17018/10132 and17199/10129; live ticks429/447. No cross-trial exact effect-clock claim.
| Trial/phase | FPS old -> new | Shield CPU ms/frame | Draw calls/frame | P99 ms |
|---|---:|---:|---:|---:|
| 1/1 | 350.01 -> 520.10 | .53004 -> .14670 | 489.86 -> 414.22 | 5.198 -> 3.446 |
| 1/2 | 450.47 -> 580.16 | .37794 -> .15497 | 388.57 -> 343.54 | 4.027 -> 2.848 |
| 2/1 | 349.85 -> 499.33 | .53571 -> .15096 | 491.31 -> 414.87 | 5.389 -> 3.948 |
| 2/2 | 449.73 -> 584.01 | .37849 -> .15462 | 388.62 -> 343.60 | 4.104 -> 3.053 |
Two runs11/11 each, all four dense frozen phase pixel pairs exact max0. Standalone12 normal/enhanced scenarios with overlap, radius/age boundaries, raise/purge/shatter max0; final27/27 includes compatible runtime, mesh creation and42 vertices. Paired timing preceded final lazy reset and trace addition; final build standalone pixels and all-map validation passed. Paired render intervals exclude explicit physics step, not ordinary FPS. Overlapping CPU/GPU scopes not additive.
Negative control4/4,640 samples/mode, same state, zero live ripples: entrance927.47->915.57 FPS (P99 2.047->2.152), village732.71->739.54 (2.163->2.263), within5% mean/10% P99. No inactive path gain claim.

## Ordinary active all maps (final default)
| Scenario | Previous FPS | Current FPS | P99 ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 681.25 | 671.00 | 2.791 | 0 |
| entrance | 866.46 | 870.91 | 2.067 | 2 |
| village | 638.68 | 602.03 | 3.837 | 2 |
| gate | 846.91 | 803.81 | 2.490 | 9 |
| courtyard | 886.95 | 819.05 | 2.249 | 16 |
| hall | 911.37 | 906.60 | 1.986 | 13 |
| boss1 | 669.40 | 701.01 | 3.209 | 108 |
| boss2 | 665.68 | 699.55 | 3.425 | 82 |
1385/1385 checks, 8/8 complete,4/8 >=800,0 measured frames >16.67ms. Mean759.24 vs770.84. Historical gate13 issues (below target, boss/entrance workload mismatch, courtyard/gate/village timing). Boss peaks differ from prior531/80; no heavy-workload inference. Focused repeat gate873.81 P99 1.917 (359 ticks), courtyard871.04 P99 2.006, hall928.61 P99 1.856,18/18 checks. Gate/yard timing drops not reproduced; gate tick differs by one, village ordinary drop not fully isolated; negative control different workload. Keep validated mesh improvement, not full 800 FPS certification.
Functional final shield geometry6243, player shield13, boss contact123, lord shield10, native operation124, normal campaign96 all pass. Route detail and canonical render gates exact repeat/baseline unchanged. No gameplay/path policy change, large stress, export or other renderer tests. Prior unrelated edits preserved.

## Next
Village A NPC render/depth submission and common prop occlusion, then forest, memory/loading, dependency/arena modularization and shared registry. Do not reactivate rejected exact cache or force tiny body batch without new evidence. Final large battle stress, full 800 FPS gate and clean export.
Evidence: report/engine6_evidence/engine6_shield_mesh_review.json
