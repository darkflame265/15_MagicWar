# Engine 6 village candidate cache and actor preparation
Base de592e9, 2026-12-11. Explicit gameplay mode remains active. No GUI, rendered FPS/memory benchmark, native build, export, bulk cleanup or stress run.

## Analysis and changes
- Previous all-map evidence recorded village prop preparation 0.13534 ms and actor preparation 0.11506 ms per display frame. These are prior measurements, not fresh concurrent measurements.
- VillageDepth already classifies residents once into ordered depth groups. Preserve all group, player ordering, node visibility, position interpolation and draw behavior. Reuse existing single-actor entry wrapper instead of allocating it each draw; compute melee pose once per optimized actor preparation and reuse in the dynamic key. Baseline fallback remains available. Actual performance not measured.
- Add reusable SceneryOcclusion.CandidateBatchCache for immutable stage layout. Key uses exact ordered actor positions and exact prop visibility bytes, with copied snapshots. On hit reuse the native broad-phase result; on miss execute the existing native solver. Static alpha cache, moving prop frame sampling, contact alpha, outline visibility and fade continue to update in the existing path. Dense roster spatial-grid fallback remains unchanged. New stage config and diagnostic toggle invalidate; cache retains only one batch per owner.
- Candidate disabled by default (reuse_exact_candidate_batch=false). Equality and copying may outweigh the benefit during continuously moving combat. Measure actual cache hit rate and FPS before enabling. Do not infer speedup from operation count. The common cache is reusable in other compatible immutable scenery owners, not automatically enabled on every map.
- First functional run exposed packed-array aliasing and failed 203 of 284 checks; corrected by explicit copies of points, visibility and depth arrays. Final 284/284 pass, clean exit. Checks include ordered native candidate equivalence, duplicate points, boundary coordinates, reordered points, tiny motion, changed visibility, empty candidates, invalid mask, changed same-size layout, stage reset and script load in project context. No full arena route or rendered parity test this turn.
- Existing storage paired probe gains --exact-candidate-cache. Both modes hold visibility-mask reuse enabled, compare original native scan vs exact candidate reuse at equal physics tick and interpolation; 180 ticks per entrance/village map, first 20 excluded, records cache hits/misses, frame timing and simulation parity. Parse-only passed. This probe does not independently prove alpha/pixel parity; run full village depth state tests with both modes and rendered visual comparison before acceptance.

## Deferred after gameplay
1. Run previously prepared boss shield and forest candidate probes, then this village cache A/B. Keep candidates disabled unless measured benefit and visual parity.
2. Full village integration regression, active rendered parity, memory and transition timings, all-map FPS and packaging. Prior 800 FPS target remains unmet.
3. Continue dead-resource verification, common render ownership and incremental arena/legacy refactoring. No source deletions or new story content.

After gameplay ends:
python tools/run_quiet.py --allow-gui --timeout 120 --log performance_reports/quiet/exact_candidate_cache.log godot -- --rendering-method gl_compatibility --script res://tests/engine6_storage_perf.gd -- --dev-maps --exact-candidate-cache
