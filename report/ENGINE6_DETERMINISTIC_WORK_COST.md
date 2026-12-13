# Engine 6 deterministic work-cost measurement v1
2026-12-12. Implemented on current local working tree. Previous native ownership, immediate entry, unit FX, retired knight passive and accepted optimizations unchanged. No FPS baseline replacement or release certification.

## Measurement layers
- Native thread_work_clock: GetThreadTimes (kernel+user CPU time; observed accounting quantum 15.625ms) and QueryThreadCycleTime (cycles, NOT conversion to elapsed time). POSIX thread CPU clock where available; missing clocks flagged without wall-clock fallback. Core step, snapshot publication, native presentation, specialist projectile collision and buffer generation have separate scopes. Main physics and presentation group scopes overlap the synchronous native scopes. Do not sum. Fine disjoint CPU time scopes can be zero or exceed elapsed due to accounting granularity; use cycles and counts, longer contiguous windows for CPU time. Fixture window includes diagnostic/hash overhead.
- Actual RenderingServer command forwarding counts clears, creates, property sets, transforms, draw commands by type, input points, triangle vertices/indices and MultiMesh buffer submission bytes. No geometry/visual changes. Boss buffer producer counts actual calls, live/capacity rows and both current/previous payloads, excluding sampled diagnostic reads. Specialist collision counters included. Detailed profiling OFF by default; no clock syscall when off. Wrapper overhead not separately benchmarked.
- 240 ticks, four native presentations per tick, fixed full-field view, fixed HP fixture, seed and deterministic route budgets. 63 additional operation counters plus existing map ledger, full trace hashes and 8 timing scopes. Headless command generation, not actual GPU frames. Historical schema/baselines intact. Separate canvas sample uses actual Viewport objects/primitives/draw calls (60 ticks, two fractions, 120 samples/map, cap120, GL 2560x1440). Not hardware rasterized pixels, GPU bandwidth or shader work.

## Repeat and contention
Historical bootstrap exact both orders. Initial production-route probe matched 7/8 scenarios; entrance trace differed in loaded and unloaded repeat. Actual formation_cover.gd and village_a.gd route scheduling uses elapsed-time deadlines. Standard measurement enables existing fixed operation budgets ONLY in benchmark entrance/village. Production defaults unchanged; optional --production-routes diagnostic retained. Failed evidence preserved.
Fixed budget probe: 3 runs, 8 maps each, 310 checks each, exact input, full physics traces, sampled visual hashes and deterministic counters. One bounded low-priority contender on inherited logical CPU mask 2 consumed 1.921875s CPU over 11.404s. Hard 30s cap and cleanup. No user process affinity/settings changed. No GPU contention or whole-machine idle certification. Cycles/times vary, counts do not.
| Map | Fixture elapsed ms (idle/loaded/repeat) | CPU ms (same order) | Cycles million (same order) |
|---|---|---|---|
| forest | 66.58/117.48/84.58 | 62.50/93.75/78.12 | 160.06/183.62/172.32 |
| entrance | 108.26/138.09/107.95 | 78.12/93.75/93.75 | 250.50/261.68/236.09 |
| village | 217.43/339.60/232.05 | 218.75/265.62/218.75 | 516.14/553.17/543.24 |
| gate | 81.87/121.96/76.31 | 78.12/78.12/78.12 | 190.59/192.66/173.98 |
| courtyard | 115.85/162.07/126.76 | 109.38/125.00/109.38 | 274.32/281.33/270.68 |
| hall | 121.49/171.05/132.45 | 109.38/140.62/140.62 | 292.80/301.62/295.47 |
| boss1 | 366.45/498.78/364.64 | 328.12/328.12/296.88 | 783.72/818.31/774.24 |
| boss2 | 368.90/516.67/391.39 | 343.75/281.25/343.75 | 888.04/884.31/867.08 |

## Independent work gate
Run from project root, with a fresh output directory:
    python tools/run_engine6_work_cost.py --output performance_reports/work_cost_next --reference report/engine6_evidence/engine6_work_cost_reference_v1.json
Serial low-priority isolated headless runs, opposite map order, strict trace/counter equality. Timing evidence is not an exact count gate. --contention adds bounded third run; --production-routes measures actual wall-time budgets and is not comparable to fixed reference. Reference comparison rerun passed with zero issues/changes. New fixture-specific reference is not an FPS rebaseline. Optional --work-reference preflight in integrated gate; strict owner, real rendered FX and old FPS release checks unchanged. Review increases and coverage changes; decreases with matching outputs are candidates, not proof of whole-frame FPS.

## Work inventory
| Map | Native draw commands/frame | Rects/frame | Polylines/frame | Transforms/frame | Native present cycles/frame (unloaded median) | Canvas draw calls/frame (separate sample) | Canvas primitives/frame |
|---|---:|---:|---:|---:|---:|---:|---:|
| forest | 0.27 | 0.00 | 0.00 | 0.00 | 1220 | 211.00 | 5908.00 |
| entrance | 4.79 | 4.10 | 0.00 | 2.55 | 5852 | 222.80 | 5898.17 |
| village | 5.04 | 3.74 | 0.62 | 2.85 | 12627 | 312.57 | 9449.67 |
| gate | 16.66 | 10.03 | 1.80 | 37.84 | 51963 | 316.65 | 12113.82 |
| courtyard | 29.83 | 15.88 | 5.06 | 32.11 | 105944 | 313.57 | 12056.67 |
| hall | 60.89 | 38.89 | 5.38 | 40.69 | 127328 | 308.70 | 11986.83 |
| boss1 | 63.85 | 50.67 | 2.76 | 62.79 | 99819 | 281.04 | 11258.80 |
| boss2 | 111.84 | 96.14 | 3.35 | 59.36 | 147372 | 302.62 | 11722.73 |

## Next work priorities
- Boss2 107371 native draw commands/960 presentations, 92292 rectangles (86.0%); boss1 61295, Hall 58455. Rectangles include health/danger and other native rectangles; break down and batch only with exact visual/order parity.
- Boss2 119367 projectile visits, 351071 grid row queries, 113717 body candidates (33554 tests), 18432000 generated buffer bytes in 240 actual calls (118606 live/192000 capacity rows, 38.2% unused). Boss1 84026 visits, 246476 grid row queries, 15679488 bytes (83607/163328 rows, 48.8% unused). Investigate capacity padding and payload reuse without changing interpolation. Bytes are generated payload, not measured GPU bandwidth.
- Hall 39058 transform submissions, 88120 polyline points, 2365440 ring bytes/960 presentations. Courtyard 81065 polyline points, 1904640 ring bytes. Target actual command and data work; preserve prior accepted paths.
- Village has few native commands but ~312.58 whole-canvas draws/frame in separate sample vs entrance222.8; isolate scenery/depth ordering work. Counts suggest investigation priority, not a proven full frame causal ranking. Full hardware pixel/overdraw, shaders and Godot render-thread cycle cost remain unmeasured.

## Validation and remaining
- Final single-job build passed. Legacy map comparator10/10, new comparator10/10, integrated parser8/8. Strict native route129/129 seven maps, campaign662/662, rendered FX257/257 including actual triangle input counts and instrumentation on/off exact pixels, unchanged simulation and no accumulation while OFF. Canvas work496 checks, 8 maps, 120 actual samples each. Initial work fixture failed boss collision coverage because old probe-only flag did not enable counters; fixed and reran. NOMINMAX warning corrected.
- No gameplay optimization candidate enabled by this measurement task. P1 actual optimization and previous FPS regression isolation, P2 all-map800 remain open. No fresh full uncapped FPS gate; previous failure unresolved. No commit/push/export.

Native DLL SHA256: 5e7651248c0468c3586ed5c8e392da5a595e5f59b0020c885a763b1aa613735e
Evidence in report/engine6_evidence: engine6_work_cost_reference_v1.json; engine6_work_cost_contention_v1.json; engine6_work_cost_production_route_mismatch.json; engine6_work_cost_reference_validation_v1.json; engine6_canvas_work_sample_v1.json. Logs work_* and work_cost_* under performance_reports.
