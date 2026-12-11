# Village A bottleneck attribution and optimization plan

2026-12-11, base 39420cb. Analysis only; Village A FPS is the primary goal. Reuse a successful solution across maps where the same workload exists, not a requirement to force every map through one renderer.

## Active reference

Source engine6_shared_scenery.json, same prior session, 1440p GL uncapped RTX3060Ti. Village 381.31 FPS (2.623ms), entrance617.29, hall740.44 (1.351ms). Per-frame normalized inclusive timings: renderer CPU1.138/0.686ms village/hall, GPU0.546/0.537, process0.474/0.113, physics0.213/0.013, native step0.00762/0.00529. Village prop prep0.215, actor prep0.142, player draw0.101, background0.080, actor draw0.068, prop draw0.016. Timers overlap and cannot be summed as exclusive frame budget. Prior static run grouping reduced nodes30->18 but left337 draw calls, no active FPS improvement.

## Fresh isolation

Two sequential GUI processes, existing quiet runner and isolated storage; no production edits. Fixed camera/pose/state after existing normal-map durable fixture lead-in. No simulated ticks in timed windows. 2560x1440 VSync off uncapped, 0.7s warmup +2.3s per sample, visibility masks applied outside timed interval. 29+16 samples, 32+18 checks, constant native checksum within each map. Different village checksum across processes; no cross-process exact comparison. First-pass full frozen baseline 337/345 calls (HUD/queued command changes), use matching337 controls. Focused pass stable village338 and hall210. Measure all visible CanvasLayer children as HUD group. Means of repeated focused samples (ms):

| Case | Calls | Frame | Render CPU | GPU |
|---|---:|---:|---:|---:|
| Village full | 338 | 0.948 | 0.807 | 0.481 |
| Village residents hidden | 261 | 0.787 | 0.651 | 0.477 |
| Village props+outlines hidden | 291 | 0.838 | 0.703 | 0.473 |
| Village player hidden | 325 | 0.959 | 0.812 | 0.500 |
| Village CanvasLayers hidden | 156 | 0.550 | 0.424 | 0.204 |
| Hall full | 210 | 0.699 | 0.564 | 0.476 |
| Hall CanvasLayers hidden | 28 | 0.313 | 0.182 | 0.165 |

Residents 77 and props47 call deltas explain most of the observed 128-call difference numerically; independent masks are not strictly additive due to batching. HUD182 both, CPU delta~0.38ms both; common large absolute cost but not village-specific. First pass combined residents+player 90 calls, renderer CPU ~0.196ms lower, props ~0.110ms lower, ground same call count and negligible/noisy timing, background details nine calls and ~0.05ms lower; native hide may slightly increase call count from batch splits, no meaningful village gain. Player alone has no consistent gain. First pass with _process(0) and frozen simulation: village2.177ms, entrance1.283ms, hall1.111ms. Without repeated update/command rebuild: village~1.006ms (matching337), entrance~0.746ms, hall~0.731ms. This is an attribution signal, not isolated pure script timing or attainable gameplay FPS. Pipeline overlap, renderer clocks and queued redraws differ. No current evidence that map extent or terrain intersection is the primary bottleneck.

## Ranked implementation plan

1. Resident presentation: measure actual ring, sprite, notice and work-command categories. VillageA.draw_people_entries uses two antialiased enemy arcs per noticed resident plus a texture quad, switches across CivilianPose atlases; village_depth_layer.prepare allocates slices/entries/pose keys and visits every group each render. Separate discrete pose/appearance packets (invalidate on animation frame, direction, attack, hit flash, work/cargo/notice transitions) from continuously interpolated transforms/depth changes. Reuse buffers and update depth membership only when crossing actual depth boundary; preserve authored order (people_draw_slices currently appends in civilian order). Evaluate existing native team-ring render assets or equivalent cached exact mesh, preserve AA and depth. Then ordered atlas/triangle-array runs with per-vertex tint, no global texture sort, no interleaving changes. Test ring/pose/atlas individually, require measured call/frame reduction and pixel/animation parity.
2. Props: precompute authored texture region, bounds, depth, mask and static draw packets; reuse exact alpha/cull state and separate continuous fade from expensive query. Frame-local candidate index already exists: do not rebuild another blindly. Measure batch all props with one native crossing, exact alpha mask lookup and cached candidates with conservative invalidation. Actual atlas/mesh batching only across contiguous compatible ordered commands and visible depth boundaries; per-vertex alpha as needed. Keep well/hearth/firewood/outline animations and alpha order; prior static grouping did not reduce draw calls.
3. Civilian AI: _resist inclusive0.532ms/tick (~0.084ms/frame at current measured rate), movement route0.1273, separation0.0984, neighbors0.0627; nested costs. Instrument busy melee.advance, nearest ally, can_touch, route separately before choosing native packed loop or exact spatial nearest lookup. Preserve strict < tie (player first then ally order), target eligibility, live updated positions, sequential separation and deadline budget. Not a priority for initial FPS lift; even eliminating all resist cost cannot meet target alone.
4. Background/details and common rendering: separate static contact shadows/ground decor from genuinely changing workstation/grave effects; dirty state cache, no frame-rate reduction for continuous effects. Common HUD182 calls is large and eligible for further true draw-command batching if village-specific work insufficient; do not arbitrarily hide widgets or lower full-rate precision. Ground base and native combat low priority.
5. Validate preparation, active, post-clear separately with fixed camera/roster/tick replay A/B/B/A and repeated real-time active trials; capture median/P99/max and draw calls, script and server CPU; pixel comparisons and moving visual checks. Reuse successful system where same workload, avoid overhead on simple maps. Target 500 FPS =2.0ms requires0.623ms (~23.7%) reduction from active reference; 600=1.667 requires0.956ms; not guaranteed. No production modifications, rebuild/export, or optimization in this analysis.

Evidence report/engine6_evidence/engine6_village_bottleneck_probe.json. Reproduce tests/engine6_village_bottleneck_probe.gd -- --dev-maps and optional --focused with run_quiet --allow-gui, GL. Logs performance_reports/quiet/village_bottleneck_ablation.log and village_bottleneck_focused.log. Existing unrelated imports untouched.
