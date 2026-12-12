# Static prop and background rendering review
Base e882543. Normal development, serial quiet tests, RTX 3060 Ti, 2560x1440 GL Compatibility, Godot 4.7.2 ed1daf0bf. Existing atlas/static run batching and native actor packet retained.

## Candidates (all default OFF)
- Settled static prop fast path: skip only visible static sprites with empty exact broadphase candidates, normal retained alpha and public fade dictionary value, no forced/visible/debug outline, player outside candidate and outline bounds, contact alpha normal. All other props take original path. Cache/visibility/run membership and culling transitions retained. First test skipped 24752 village and 19394 entrance prop preparations across candidate visits including warmup. No actor or art removal.
- Empty background retention: avoid repeated redraw when retained ground/detail/shield/graves own their commands, no exit regions, no visible entry boundary or deployment rifts, village terrain exclusion. Transition into empty queues a clear redraw; any nonempty input restores original path. Exact opacity helper for deployment; original draw math kept inline. Candidate predicate runs within actor-prepare scope, not free. Empty skip 1320 frames per map in first active comparison including warmup. No broader background owner replacement.
- Ordered static run mesh: existing same-opacity contiguous atlas runs, preserve quad order, original bounds and atlas region UVs, same modulation. One mesh per run head, lazy bounded cache invalidated on stage/atlas clear. Falls back when any region missing or singleton run. Not used on entrance (no default atlas). Existing renderer already batches matching texture commands. No new native build.

## Paired active rendered comparison
240 physics ticks, first30 excluded, alternating candidate/reference order; 840 measured render intervals/mode, after two settling frames. Same native checksum/clock/bullet count per pair. Native actor packet remains on in both modes; fixed fade delta zero for equal comparison, so not ordinary gameplay FPS. Second runs timing-only. The first mesh test intentionally fails strict pixel acceptance; timings retained as rejected evidence, second timing-only confirms no benefit. No claim of whole-map 800 FPS or stress verification.
| Trial / map | FPS old -> new | Prop prep ms old -> new | P99 ms old -> new |
|---|---:|---:|---:|
| settled/village | 751.57 -> 748.99 | 0.13357 -> 0.12961 | 2.545 -> 2.564 |
| settled/entrance | 951.53 -> 949.07 | 0.05169 -> 0.04709 | 1.720 -> 1.834 |
| background/village | 763.13 -> 776.38 | 0.13166 -> 0.13185 | 2.285 -> 2.298 |
| background/entrance | 952.77 -> 952.50 | 0.05180 -> 0.05269 | 1.619 -> 1.966 |
| mesh/village | 754.22 -> 748.64 | 0.13339 -> 0.13382 | 2.176 -> 2.378 |
| mesh/entrance | 919.01 -> 906.15 | 0.05373 -> 0.05466 | 1.930 -> 1.939 |
| settled_repeat/village | 769.48 -> 765.05 | 0.13145 -> 0.12602 | 2.147 -> 2.095 |
| settled_repeat/entrance | 956.39 -> 964.60 | 0.05187 -> 0.04714 | 1.728 -> 1.686 |
| background_repeat/village | 747.26 -> 769.93 | 0.13493 -> 0.13327 | 2.452 -> 2.472 |
| background_repeat/entrance | 947.97 -> 953.39 | 0.05308 -> 0.05330 | 1.784 -> 1.698 |
| mesh_repeat/village | 761.26 -> 760.86 | 0.13182 -> 0.13287 | 2.257 -> 2.169 |
| mesh_repeat/entrance | 941.24 -> 953.04 | 0.05275 -> 0.05219 | 1.772 -> 1.746 |

Settled candidate prop scope improves both repeats but village whole-frame FPS falls both trials. Background candidate village mean improves both trials, entrance first P99 increases 1.619->1.966 (21.4%), not replicated in second trial, and actor-prepare scope rises due predicate. Conservative default off pending better common background scheduling and dynamic transition validation. Mesh village draw calls 270.7595 both modes in both trials; mean FPS does not improve. Entrance negative control draw calls225.0476, no atlas mesh. No production activation.

## Correctness and decision
Settled and background each 10/10 exact pixels (20 total), initial tests20 checks each. Mesh 5/10 exact (entrance negative control); all five village images differ at max channel1 (4697..5495 changed channels). No assertion of root cause beyond differing sampling/rasterization path. Mesh rejected regardless of speed. Initial mesh fixture18 checks with pixel failures; second timing-only8 checks passes, including candidate path actually exercised. Timing-only repeats of other candidates8 checks each. Default and settled/background depth state each9326/9326, exact fade/outline/depth checks. Canonical route/native and render gates repeat exact, no baseline changes. Resource audit: unresolved review34, static closure289, test/tool closure177, unresolved scripts/export conflicts0. Existing production visuals and algorithms retained, candidate branches off. No full ordinary all-map FPS retest, no export or new DLL in this step; matched scope tests do not certify global FPS.

## Next
Forest rendering: prioritize actual background/terrain and traveler/outline submission costs; avoid more rejected micro-variants without evidence. Then RAM/VRAM, stage transitions, dependency and arena modularization, shared content registry, large battle scaling, final800 FPS. Evidence: report/engine6_evidence/engine6_static_prop_review.json
