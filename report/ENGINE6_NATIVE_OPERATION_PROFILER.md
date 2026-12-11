# Native ordered shield commands and scripted projectile counters
Base 39e82f8. Operation-first development; bounded serial low-priority headless tests and one single-job low-priority template_release native rebuild. No game detection, GPU drawing, FPS/timing measurement, package export or background work. No new optimization algorithm enabled.

## Implementation
- native/shield_impact_render.hpp uses one templated ordered emitter with CanvasSink (production RenderingServer submissions plus original CanvasItem.draw_arc) and TraceSink (headless argument recording). Same geometry, transform, tint/fade, AA, reset and order; no diagnostic allocation/branch in production sink. New static BulletSimulation.trace_shield_impacts API. This records the native command generation path, not actual driver submissions or rasterized pixels. Refactor is covered by argument parity; actual rendered parity remains pending consolidated validation.
- BulletSimulation.advance dispatches once to advance_impl<true/false>; 21 counters are compile-time eliminated in false instantiation, default counting false. Per-instance set_operation_counting(bool) explicitly resets counters; clear() preserves profiling mode and cumulative counts. Extra code size and single dispatch overhead not measured. Counts only advance (not incoming/guidance query APIs, ward/footprint static helpers, native IndependentBattleHost collision, or actual duration). Count grid clears, body candidate and bounds/precise tests, wall candidates before team/type rejection, wall bounds passes/segment tests, player/boss shield candidate and circle tests, sort comparator calls, contact resolution, removal visits. Sort comparison count implementation/version dependent.
- tests/engine6_native_render_probe.gd converts recorded arguments into common recorder metrics, compares ordered world points within 0.001 units and scalar/color/basis within 0.000002, exact primitive order, counts/AA, and reset. Six standalone scenarios including dense normal/enhanced, mixed/future/expired, early, empty. Native vs GDScript original separate-transform reference. No approximate tessellation. Enabled and disabled collision variants use exact same 12-tick synthetic input and compare full recorded damage/impacts/player damage/live render buffers. 97/97 checks, 333 queued/resolved contacts, 658 visits, 148 wall segment tests; disabled counters zero/reset verified.
- Existing whole-map fixture gains optional --native-operation-probe, enables collision counters after deployment/warmup; samples same native emitter at 20 points per map plus existing reference. Original map baseline unchanged; separate native baseline and exact gate, all 21 collision counters and 11 render counters checked. Nonboss scripted advance counters are zero because those maps use IndependentBattleHost; not zero total collision cost.

## Results (240 measured ticks, authored development rosters)
| Counter | Boss 1 | Boss 2 |
|---|---:|---:|
| Bullet visits | 84026 | 119367 |
| Grid clears | 1152000 | 1152000 |
| Grid inserts | 18960 | 18960 |
| Grid cell visits | 722956 | 1032906 |
| Body candidates | 66285 | 113717 |
| Body precise tests | 15954 | 33554 |
| Directional shield tests | 1132 | 4321 |
| Wall candidates | 4621430 | 6565185 |
| Wall bounds passes/segment tests | 44 | 16 |
| Boss shield candidates | 90 | 1300 |
| Boss shield circle tests | 83 | 1036 |
| Player shield candidates | 22811 | 33457 |
| Player shield circle tests | 2492 | 4933 |
| Contacts queued/resolved | 49 | 31 |
| Sort comparisons | 40 | 19 |
| Removed bullets | 419 | 761 |

Wall candidates = 55 walls per visited projectile in both phases. Only 44/16 segment tests. Broadphase includes intentional early team and terrain exemptions; not all candidate iterations are equivalent to precise collision. Next optimize eligibility by bullet team/kind/player-owned category, preserve original wall index order and contact ordering; precompute ordered eligible wall lists per advance, then consider spatial filtering for remaining walls. Separately evaluate touched-cell/epoch grid clearing and sparse/ordered cell traversal. No CPU cost ranking inferred solely from counts.
Native shield command samples equal script counts: boss1 transforms 55, polygons/polylines 45 each, arcs 10; boss2 160, 130 each, arcs 30. Dense enhanced synthetic 72 transforms/60 polygons/60 polylines/12 arcs. Actual GPU draw calls unknown.

## Verification
- One forward probe plus two bootstrap and two canonical independent forward/reverse runs; each 180 existing +242 new probe checks, identical per-map native row and previous baseline. Canonical gate zero changes/issues. Exact disabled whole-map gate 2x180/180, existing render gate 2x3329/3329, operation gate 2x82/82 unchanged. Native gate Python 9/9. Boss contact 123/123, shield geometry 6243/6243, shield area 13 pass lines, campaign 503/503 (first run omitted --dev-maps, failed; corrected rerun passed). Rebuilt DLL and source committed together. No actual pixel/FPS claim; previous package unchanged.
- Existing AGENTS operation-first rules retained; run python tools/run_engine6_native_operations.py --output performance_reports/quiet/<new-dir> for native covered changes. Explicitly review new baseline differences, never silently update. Counts and sampled output are version/workload-specific, not complete state proof.

## Next priority
1. Reduce wall candidate loops with ordered eligibility lists and exact same contact resolution; measure before/after per category, include friendly, neutral, background, player-owned, boss kinds, moving walls/finite HP/tie order. Keep old branch for reference and require whole-map state parity.
2. Reduce empty grid clears via touched-cell tracking and grid scans; compare counts and exact outputs.
3. Village total path work, graph validation and cache misses; route budget fairness and active movement coverage. Continue retained boss AA commands, common village/forest depth, resources/transition, registry/dependency cleanup. Final authorized integrated rendered parity, stress, package and 800 FPS gate separate.

Baseline: report/engine6_evidence/engine6_native_operation_baseline.json
Evidence: report/engine6_evidence/engine6_native_operation_validation.json
