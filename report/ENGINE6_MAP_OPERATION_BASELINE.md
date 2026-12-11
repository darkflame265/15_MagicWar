# Authored-map operation baseline (phase 1)
Base a474581. Operation-first policy. Short serial low-priority headless only, 25s timeout per process. No game detection, background tasks, GPU render/pixel/FPS/timing measurements, native rebuild, stress or export. No production gameplay changes or default candidate activation.

## Fixture
- tests/engine6_map_operation_profile.gd runs all seven authored development maps, both boss phases (eight scenarios), fresh arena per visit, fixed seed, fixed CombatEffects test clock, scripted player shield at measured ticks 90/150, laser requests every 36 ticks subject to cooldown on nonboss maps. Durable HP for player/roster and boss. Authored development roster, not a full survival campaign. No manual movement, no complete visual render loop.
- Wait for actual native import (bounded 720 fixed 60Hz ticks; observed 1/16/39/61/61/84/95/95 ticks), then warm up 60 ticks (165 after explicit phase-II awakening). Measure 240 ticks AFTER warmup per map, 1920 per process. Initial incorrect fixed-60-tick pre-import setup failed on gate; corrected to normal deployment completion. Startup and warmup work excluded from measured counters.
- Village entrance/A enable both operation-budget candidates only in fixtures; production default unchanged. Independent boss spell/blade RNG seeded after import before measured warmup. Check native completes exactly 240 ticks, zero legacy AI ticks and valid phase. Each tick hash binary variant encoding of sampled native checksum/roster, HP, position, battle counts, clock, mana, shield state, civilian/traveler state, scripted boss state, hazard data. This is sampled state, not complete simulation state or proof of general determinism.
- 40 integer counters per scenario (8 route, 16 native cumulative deltas, 11 logical script-reference render, 5 fixture work/sample/request counts). Every 12th tick, record actual script-reference shield impact arguments for player and boss (boss anchor-relative center), and hash live scripted bullet render buffers in boss maps. 20 samples/map. map.bullet_samples is sum of live boss bullet instances across samples, not actual submissions/unique bullets; zero on nonboss means not sampled. Reference-only shield commands, no native C++ command recording or complete visual pass. Native projectile candidates exclude scripted boss projectile collision. Route calls do not count inner intersection operations. Zero in other categories is not absence of all relevant work. No aggregate weighted score.
- tools/run_engine6_map_operations.py uses shared low-priority fixture runner with optional user args, forward and reversed scenario order, two independent processes, strict required scenarios/counter set and workload invariants. Repeat compares all row fields/counters; baseline flags increased measured counts, changed invariants, changed workload or sampled output; other reductions reported for review. No automatic baseline writes. Separate reviewed canonical baseline preserves old operation and render baselines. --bootstrap only compares repeats.

## Results
Each of four complete independent runs (initial forward/reverse and canonical gate forward/reverse) 180/180 checks, all eight row payloads identical regardless of order. 7680 measured native ticks total across four runs. Gate repeat_equal true, zero baseline changes/issues.
| Map | Roster | Director cells | clear_travel calls | native projectile candidates | peak bullets |
|---|---:|---:|---:|---:|---:|
| Forest | 5 | 4921 | 1342 | 0 | 0 |
| Entrance | 13 | 18942 | 1609 | 192 | 2 |
| Village A | 41 | 42741 | 4274 | 72 | 2 |
| Gate | 50 | 31960 | 0 | 2714 | 9 |
| Courtyard | 62 | 13840 | 0 | 3786 | 16 |
| Hall | 77 | 22310 | 0 | 3664 | 19 |
| Boss 1 | 77 | 30634 | 133 | 0 | 530 |
| Boss 2 | 77 | 37280 | 162 | 0 | 876 |

Village A: 881 static link misses, 896 requests, 2656 selection slots, 2124 link slots, 1737 escape work vs entrance 669; movement budget zero in both native traces. Boss reference samples: phase1 transforms 55, polygons/polylines 45 each, arcs 10, live bullet sample sum 6852; phase2 160, 130 each, 30, 9680. All native buffer reallocations zero within measured windows, not including initialization. These are real counters for this authored fixture, not a relative FPS or total performance ranking. Actual all-map 800 FPS remains final separate gate.

## Regression and limitations
Map gate Python 10/10 (order, growth, reduction, coverage, digest, missing/duplicate, ticks, invalid counter, boss coverage, policy), existing operation and render gate Python 9/9 each. Previous operation 2x82/82 and render 2x3329/3329 exact unchanged. No final runtime errors. No actual simultaneous competing workload test. No claims of new FPS improvement; test-only data collection, no native changes. Existing unrelated local edits preserved. Headless setup still allocates resources and uses CPU; keep bounded.

## Next
1. Extend operation counts to native shield submission and scripted boss projectile contact kernels, without duplicating visual formulas; low-priority bounded native build only when necessary/approved. Include whole-map render-state/command samples for retained NPC, occlusion and scenery, distinguish actual renderer draws.
2. Reduce village total route work: graph revalidation, static link cache misses and inner footprint tests; calibrate fixed budget/fairness and native movement replan coverage before activation.
3. Optimize boss ordered AA geometry/command retention; common village NPC/prop rendering and forest depth. Preserve measured counters and sampled outputs. Keep unverified candidates off until consolidated rendered acceptance.
4. Continue resources, transitions, code dependencies, content registry, stress and final approved all-map FPS/pixel/packaged gate before production expansion.

Command: python tools/run_engine6_map_operations.py --output performance_reports/quiet/<new-dir>
Baseline: report/engine6_evidence/engine6_map_operation_baseline.json
Evidence: report/engine6_evidence/engine6_map_operation_validation.json
