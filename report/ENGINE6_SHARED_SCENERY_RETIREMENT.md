# Engine 6 shared scenery and retired sentry checkpoint

2026-12-11; base ba05465. User requested all-map reusable optimization, no map-specific duplicate implementations.

## Retired role and compatibility

Remove BattleSentry script/UID, native sentry state/AI/contact/pose/special rendering, role recruitment, display names and obsolete behavior fixtures. Keep numeric role 5 as RETIRED_SLOT_5 / RetiredSlot5; reject it in script spawn and native setup, preserve other role IDs and metadata stride. Existing legacy large-battle fixture substitutes two reserve archers, total 61 unchanged; normal campaign archers and all seven roster counts preserved. AGENTS updated; no retired flank/volley/aura/items restored.

## Common rendering changes

SceneryOcclusion frame-local candidate query: small raw scan, native packed-point scan for medium, grid with conservative fallback for large, original half-open rectangle/depth/pixel alpha preserved. Forest and VillageA-derived maps share it; hall/duel no independent props. Cached authored depth ordering also used by inline preparation/settling. Common active civilian retained layer avoids redundant node writes and merges consecutive same-alpha static commands only across unoccupied depth groups and invisible outlines, preserves draw order and all visible props. No geometry, textures or animation timing changed. Grouping reduces active CanvasItems, not actual draw calls. Full retained preparation/settling and true texture/mesh batching remain.

## Exact and rendered evidence

4692 exact checks (including role rejection, entrance 2 archers, actual authored maps and up to 5000 points). Final 1440p GL uncapped profile: 10 frozen comparisons, 10 active samples, 94/94, all frozen pairs exact pixel hashes. Frozen village 30->18 prop nodes / 30 presented, entrance19->5 /19 presented. Draw calls337 and223 unchanged.

| Frozen sample | FPS | P99 ms | Render server CPU ms |
|---|---:|---:|---:|
| village_control_a | 425.54 | 3.820 | 0.981 |
| village_optimized_a | 463.35 | 3.323 | 0.941 |
| village_optimized_b | 420.02 | 4.110 | 1.005 |
| village_control_b | 452.53 | 3.428 | 0.939 |
| entrance_control_a | 682.17 | 2.689 | 0.688 |
| entrance_optimized_a | 706.42 | 2.405 | 0.672 |
| forest_control_a | 711.97 | 2.368 | 0.633 |
| forest_optimized_a | 715.75 | 2.266 | 0.632 |
| gate_control_a | 775.45 | 2.105 | 0.641 |
| gate_optimized_a | 777.45 | 2.082 | 0.640 |

| Active sample | FPS | P99 ms | Max ms | >16.67ms |
|---|---:|---:|---:|---:|
| village_control | 382.13 | 4.837 | 6.910 | 0 |
| village | 381.31 | 5.029 | 6.917 | 0 |
| entrance | 617.29 | 2.711 | 3.867 | 0 |
| forest | 551.98 | 2.975 | 4.082 | 0 |
| gate | 717.72 | 2.208 | 3.224 | 0 |
| courtyard | 719.52 | 2.530 | 3.838 | 0 |
| hall | 740.44 | 2.374 | 4.219 | 0 |
| boss1 | 480.96 | 4.503 | 7.954 | 0 |
| boss2 | 490.93 | 4.313 | 6.154 | 0 |
| compact5000 | 279.01 | 10.196 | 15.099 | 0 |

Total active sampled frames 38866, all zero legacy ticks. Village controlled switch A/B: 382.13->381.31 FPS, equal starting checksums but different ending checksums (existing deadline-dependent path scheduling); no controlled simulation speedup claim. Historical baseline 431.34 FPS used different run conditions; do not infer a regression from unmatched data. Mean process CPU 0.500->0.474ms, prop prep0.238->0.215, actor prep0.150->0.142, renderer CPU1.126->1.138. No clear full FPS improvement. Frozen ABBA village mean 439.04->441.69 FPS. Static node reduction and exact visuals verified, no actual draw-call reduction.

## Civilian detailed profile

Added opt-in fine-grained stamps without modifying AI. Active optimized: totals divided by 601 measured physics ticks (nested phases overlap):

| Phase | ms / physics tick |
|---|---:|
| civilian_resist | 0.5320 |
| civilian_move_route | 0.1273 |
| civilian_separate | 0.0984 |
| civilian_move_neighbors | 0.0627 |
| civilian_nearest_threat | 0.0596 |
| civilian_move_steer | 0.0594 |
| civilian_alerts | 0.0585 |
| civilian_idle | 0.0324 |
| civilian_setup | 0.0119 |
| civilian_escape_plan | 0.0003 |

Resident separation updates positions sequentially; a stale spatial grid would alter behavior. Defer until exact order and timing parity plus measurable gain; native route and resident logic unchanged. Priority: actual render draw command/texture batching with shared depth order; then pose cache, preparation/settle retention and measured AI path/resist costs. Do not set an FPS target as achieved.

## Regression and release

Native DLL built. Ten isolated light suites passed, live profile hashes/mtime unchanged. 27 extra headless runs passed incl. exact candidates, 36857 footprint checks, 5937 depth state, 783 partition, 503 campaign, 319 inspection, 1126 deployment, 131 route, 100 transition, both owner modes, Engine2/3/4 and full normal-HP seven-stage scripted boss victory 33/33. Initial comparison test hash API and typed empty array corrected, initial route deadline run lacked --dev-maps and corrected invocation passed. No outstanding observed runtime errors in final runs.

New clean export build/engine6_shared_20261211, existing release untouched. 629 PCK entries, no tests/report/build/performance_reports or battle_sentry path. DLL SHA matches source build. Headless startup180 frames and 200-unit courtyard combat 429 native ticks, legacy0, exit0. Packaged GUI/human quality and multi-hour stability not verified.

Evidence: engine6_evidence/engine6_shared_scenery.json. Local logs shared_scenery_profile3.log, shared_reg_*.log, shared_clean_*.log in performance_reports/quiet. Captures in isolated test user data, shared_scenery_visual if copied.
