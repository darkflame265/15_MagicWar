# Engine 6 village depth retention and director candidate reuse

Local date 2026-12-11. Reference 3500ee1. Scope: remaining priorities 6-9. Preserve map dimensions, collision rules, art, animation, timing, native authority and rollback.

## Changes
- Active native civilian scenes share an arena-owned retained depth stream. Background, graves, resident groups, player, prop and footprint commands retain original order at z=0 behind arena overlays; native presentation remains z=1. Single immutable texture props reuse draw commands and change only modulation. Dynamic well/firewood/hearth/anvil/smoke remain live. Residents reuse their local draw commands when discrete animation, facing, tint and state are unchanged; movement updates transform, melee/notice stay live. Conservative candidate bounds and original occlusion alpha policy preserved. Dead, moved, hidden, reset, handoff, pause and resume states checked. Preparation, paused, legacy and non-civilian scenes retain original path.
- Warm exact static route graphs one per preparation tick, for civilian safe and movement fields. Do not delay combat; existing geometry invalidation and lazy path remain. Instrument route initialize, advance and graph builds. Measured Village A cold builds 693/726us, hits 26/27us; entrance 407/445us vs 14/15us. This shifts work, not a universal route-search acceleration.
- Large native director pass caches enemy-filtered candidate indices and positions by representative crowd cell and actor team. First 12 entries per original cell counted before filtering, exact roster order and distance comparisons retained. No HP/position changes in planning pass; support/cleric selection remains original; cache rebuilt each pass, bounded grid/size eligibility. No change to AI frequency or combat rules.
- Rejected two prototypes: GDScript footprint interval index (6000 identical queries 13.916/13.608ms control vs 17.048/16.708ms indexed; same 2491 clear answers, 48000 map checks passed, one too-strict assertion about broad-phase false positives outside extent failed). Raw unfiltered director candidate reuse passed parity but several timings regressed. Neither is in production.

## Rendered results
RTX 3060 Ti, GL Compatibility, 2560x1440, uncapped, VSync disabled. Separate windows run sequentially; active fixtures use durable HP and scripted input. First run retained rendering with original DLL, second final DLL and route instrumentation/warmup. Pause fallback added after rendered run and verified headless.

| Case | First run FPS | Final run FPS | P99 first/final ms |
|---|---:|---:|---:|
| Frozen Village A inline A | 381.66 | 395.71 | 3.979 / 3.723 |
| Frozen Village A retained | 404.87 | 431.53 | 4.534 / 3.608 |
| Frozen Village A inline B | 380.13 | 381.14 | 4.098 / 4.554 |
| Frozen entrance inline | 660.31 | 678.68 | 2.541 / 2.437 |
| Frozen entrance retained | 682.09 | 733.39 | 2.802 / 2.236 |
| Active Village A 12s | 351.56 | 361.77 | 5.222 / 5.040 |
| Compact 5000 30s | 293.86 | 302.77 | 10.617 / 9.911 |

Both frozen Village A captures differ only 4 of 3,686,400 pixels by at most one channel level. Entrance captures identical. Render-only movement/fade/debug pair 682 differing pixels including changing FPS counter; after masking only that counter, 14 pixels at most one channel level differ. 16 captures locally retained. Static prop draw submissions during frozen sample zero. First frozen P99 slightly worse; final improved. No blanket pixel parity claim for all live play.
Village active historical 286 -> 361.77 FPS, not matched active trajectories. Final normalized CPU ms/frame: parent world .1223; depth prop prepare .1989, actor prepare .1487, prop draw .1214, player .0978, background .0783, actor draw .0710; renderer CPU 1.1419. Do not compare parent world alone to the old 1.4117ms scope after moving commands. Specialist decision .1326ms/frame (P99 2.082ms/record); route advance 30 samples, P99 4.131ms; remaining incremental route tail. Native step .0079ms/frame.
Compact 5000 same 1919 ticks, same start/end checksums (13523253219169343014 / 11774975506279384364), identical event counts, 4960 survivors and zero safe E landings in compact field. Prior/final 16.869/15.791ms max, >16.67ms 1/0, >8.33ms 328/303; native step P99 8.318/7.577ms; cumulative director_us 919555/574602. Separate runs and one finite sample, not guaranteed frame ceiling. Render present .9362ms/frame still a major cost.
Same C++ executable reference/candidate: 192000 oracle checks, 15/15 scenarios, 3420 exact strict tick hashes. Compact 5000 mean 3.102 -> 2.874ms, P99 10.917 -> 8.964ms, director tick 8.878 -> 7.446ms; spacious 5000 1.913 -> 1.771ms and P99 6.272 -> 5.326ms. 48-edge 5000 mean 4.359 -> 4.143ms, director 15.586 -> 14.249ms. Some small/512-edge results vary or slightly worsen. No universal performance guarantee.

## Verification
Native build passed. 32 and 35 rendered assertions pass; 5937 final depth/alpha/order/lifecycle/prewarm/pause assertions, 783 partition and 81 recruitment checks; 10 basic and 15 additional headless suites pass, live config hashes and timestamps unchanged. Existing import modifications excluded. No full manual campaign, subjective audio/focus, or comprehensive rendered pause/resize certification.

## Remaining priorities
1. Analyze resident incremental route deadline overrun (4.131ms) and render server/remaining dynamic prop preparation; preserve visuals and original routes. Validate pause/resize interactively and expand retained path to preparation only if exact work sockets/effects can be maintained.
2. Profile remaining director and native present tails on matched large combat snapshots; no premature AI simplification.
3. Deployment density and safe mass landings; preserve collision safety.
4. Full normal-HP campaign play, subjective sound/UI/focus and visual review.
5. Legacy deletion after parity, final comprehensive benchmark and report.

Evidence: engine6_evidence/engine6_village_depth_director.json. Logs performance_reports/quiet/depth_*.log, images performance_reports/depth_validation_visual/. Reproduce: tests/engine6_village_depth_profile.gd -- --dev-maps (rendered), tests/engine6_village_depth_state_test.gd -- --dev-maps (headless), tools/benchmark_engine6_spatial.py --reference 3500ee1 --terrain-rich.
