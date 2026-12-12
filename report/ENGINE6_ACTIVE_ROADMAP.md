# Engine 6 revised priorities and offline performance audit
Base bccabba. User explicitly requested the revised roadmap and reactivated DBD/concurrent gameplay mode. This checkpoint is offline analysis only: no Godot launch, FPS/CPU/GPU/VRAM benchmark, live telemetry, game/process detection, native build, stress, export, archive or asset cleanup. Only small Python tests and existing committed JSON reads. Normal mode requires explicit user release.

## Already delivered / no automatic repeat
- Stage-owned art and collision mask lifetime: abe9c1f, f51b390, 74dfb3e. Cumulative 203.35 MiB renderer texture reduction versus pinned-all control, not OS VRAM or incremental saving. Resident atlas release b3488ea: 64 MiB same-state monitor reduction. Storage audit a2c5fde moved historical data and pruned regenerable cache, project 8.274 -> 2.706 GiB then; archive on same drive not freed disk.
- Campaign transition isolation ba05465, resource lifecycle 31 paths verified; actual cold/warm transition latency still not fully isolated. Legacy options extraction 4c5097f, dependency separation 6a60ef4, scalability policy c0aa8bd. Do not reopen generic RAM/VRAM, loading, unused assets, arena refactoring or registry tasks without a specific remaining issue.
- Forest retained player and traveler stable buckets 5325b38/24ffea0/74dfb3e. Native wall/touched/sparse and wall-list reuse accepted in 4b84aae. Extended terrain grid/prepared edges and fair queue remain off. Shield mesh 55e429a and native village actor packet e882543 accepted. Last village preparation/static prop candidates c8f8a18/bccabba rejected or pending; do not reimplement unchanged. No new production feature or algorithm toggles this checkpoint.

## P0: isolate measurement variance (partly resolved, cause still unknown)
Offline tool tools/audit_engine6_saved_performance.py groups historical fixed replay visits by full stored trace arrays, hash, initial state and schedule fields, not hash alone. Validates complete scenario pairs and renderer metadata. Focused 3-map repeats are explicitly recognized as intentionally incomplete full campaigns, not silently accepted as full gate evidence. The historical fixed diagnostic is not ordinary real-time FPS or exhaustive visual parity.
| Scenario | Matching groups | Min-max FPS within each group |
|---|---:|---:|
| forest | 1 | 548.46-729.15 (n=4) |
| entrance | 1 | 548.90-854.32 (n=4) |
| village | 3 | 599.99-599.99 (n=1), 515.69-598.51 (n=2), 675.74-675.74 (n=1) |
| gate | 1 | 764.15-869.52 (n=4) |
| courtyard | 1 | 778.38-861.10 (n=4) |
| hall | 1 | 812.48-909.94 (n=4) |
| boss1 | 1 | 547.08-671.15 (n=4) |
| boss2 | 1 | 623.01-688.79 (n=4) |

Seven maps have four matching sampled traces, village has three distinct groups. Forest spread 32.9%, entrance 55.6%; draw-call means identical within groups. Historical GPU clocks/temperatures retained, device-wide counters cannot establish causality. Same-build focused repeat comparison: packet-era gate689.02->818.59, yard798.40->826.34, hall843.95->913.34 with matching recorded workload metadata, not full traces. Thus cross-run variance exists even outside candidate maps. Cannot conclude clock, thermal, allocation, OS contention or driver-state cause.
- Gate correction: mismatch still fails, but do not label unmatched renderer/workload rows as measured regressions. Include shots and recorded HP/boss HP when available. 800 FPS target remains independent. Same metadata is necessary, not proof of equality. Old evidence untouched; old textual issue counts remain historical.
- Known replay limitations: original fixed replay does not control civilian wall-clock route budgets; later post-operation matched replay uses deterministic fixture budgets and expanded civilian/bullet data, but its all-on mode includes rejected terrain switches. Village depth prepare also reads actual process delta for fade unless fixture override is set. Do not reuse those old settings as production acceptance. After explicit game-end, use production defaults, fixed fixture-only clock/inputs and explicit fade delta; record full relevant state/visual signatures and warmup/visit order. Compare fresh-stage and sequential-route visits with identical workload; use paired alternating order and independent process repeats. Historical device telemetry is diagnostic only. Do not change production scheduling to make benchmarks match. Require identical traces, comparable samples and render context before causally comparing times; if not, classify unmatched and report why.

## P1: remaining measured costs (historical latest ordinary full-map run e882543)
Normalized by display-frame sample count; nested CPU and GPU scopes overlap and must not be summed. 800 FPS requires 1.25ms average. Actual current bccabba has not been remeasured; static candidates off. These ranks guide investigation, not claim savings.
| Map | FPS | Frame ms | Gap to 1.25ms | Render CPU | Render GPU | Process CPU | Physics total | Native step |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| forest | 665.39 | 1.503 | 0.253 | 0.7051 | 0.5241 | 0.1006 | 0.0293 | 0.0030 |
| entrance | 837.94 | 1.193 | 0.000 | 0.6388 | 0.5148 | 0.1663 | 0.0343 | 0.0029 |
| village | 601.78 | 1.662 | 0.412 | 0.7773 | 0.5435 | 0.3029 | 0.1354 | 0.0048 |
| gate | 689.02 | 1.451 | 0.201 | 0.7481 | 0.6071 | 0.1178 | 0.0144 | 0.0055 |
| courtyard | 798.40 | 1.253 | 0.003 | 0.6733 | 0.5423 | 0.1099 | 0.0120 | 0.0044 |
| hall | 843.95 | 1.185 | 0.000 | 0.6641 | 0.5289 | 0.1385 | 0.0118 | 0.0049 |
| boss1 | 624.12 | 1.602 | 0.352 | 0.8453 | 0.5517 | 0.1923 | 0.1158 | 0.0000 |
| boss2 | 587.61 | 1.702 | 0.452 | 0.8331 | 0.5995 | 0.1926 | 0.1347 | 0.0000 |

Render-server CPU is the largest listed scope on all 8 maps (0.639..0.845ms/display frame); GPU second (0.515..0.608ms). Common simulation is not the first target for the recorded rosters; boss-specific native projectile work remains separately measurable. Forest depth split .2171, village prop preparation .1411, actor preparation .0601 after accepted native packet. These map-specific costs merit work only with evidence of a new algorithmic opportunity. Do not repeat previously rejected caches/mesh variants.

## Single active roadmap (supersedes historical pending lists)

P0a highest priority: user rejects temporary engine substitution. Mandatory native ownership contract now at top of AGENTS.md, native import failure stops instead of automatic fallback, strict default all-seven-map owner gate before integrated rendered validation. Current compatibility smoke103/103 passes but strict gate correctly fails at Hall (five owners verified, two failed checks, boss not reached). Current Hall temporary playable exception is unaccepted release debt; keep only until validated native candidate replaces it, never extend. DBD still active: native rebuild and acceptance blocked. Next after explicit permission: single-job build, require-native focused and actual-boundary opt-in route, validate no muster and early enemy/ally action, switch normal Hall to native, remove compatibility, run strict default owner gate and phase-specific FPS/pixels. No more temporary script micro-optimization. See ENGINE6_NATIVE_OWNERSHIP_CONTRACT.md.

1. P0 variance isolation: offline audit and gate classification done; normal-mode controlled replay still pending. During DBD, only static analysis and bounded operation/functional checks if relevant. Stop at the boundary rather than fabricate timing results.
2. P1 common remaining bottlenecks: map comparison above done from saved evidence. Next inspect common retained canvas/renderer submission, per-layer command/visibility/update counts and native presentation bridge, only where actual duplicated work is demonstrated. Preserve all prior accepted algorithms; no scene/art reduction or speculative microvariants. During DBD prefer read-only code and exact command counters, candidate switches off until allowed real performance and pixels.
3. P2 scale check: existing earlier endurance evidence is historical; current build needs fixed workload scaling and later actual rendered stress. No large runs while DBD active.
4. P3 target gate: every map and both boss phases, repeated matched normal-play measurements, 800 FPS target and regression gate. Distinguish actual gameplay FPS from isolated render intervals. No averaging away slow maps.
5. P4 release: current DLL/PCK/EXE consistency, full route smoke, packaging audit and manual play acceptance. Previous package historical; no export during DBD.
6. P5 new maps/units/story: reuse common systems; explicit ownership and test registration. Further RAM/VRAM, loading, cleanup or modularization only when concrete reproducible problems emerge.

## Verification
New offline audit tests 10/10; existing performance gate expanded tests 8/8; all read from committed historical evidence or tiny synthetic fixtures. Initial offline parser rejected intentional 3-map repeat because full-campaign complete=false; corrected to require regression_repeat=true, failed=false, rendered_failed=false and exactly gate/courtyard/hall. No live data collected. No gameplay or native binaries changed.
Evidence: report/engine6_evidence/engine6_saved_performance_audit.json
