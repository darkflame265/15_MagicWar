# Engine 6 dense rendering and collision row spans (2026-12-15)

Parent f3354b0. Build 8730c8621c75894c deployed and fresh process loaded; SHA256 3167823315dd3ccd9b19c13d943aa4450241fc72a4b72a102cdfd9f206b94509. Evidence: performance_reports/dense_20261215/ (attribution, matched, matched_sigils, inserted_rows, map_parity, owner, practice, scale, fixed_v4, fixed_v5_a/b, live30).

## Diagnosis and accepted changes
- Frozen authored courtyard, durable 1000 visible units, existing body batch: 1332 total canvas draw calls. Marginal removal: bodies 10, air 315, underlay 308, warnings 291, info 214. Not additive GPU/CPU times; renderer timing drift. Existing body batch preserved (10 atlas runs in this fixture).
- Shared exact AA underlay arc runs, max32, flush before other commands or transforms. At 200/500/1000 units native-only paired render interval 3.457 -> 3.215, 7.881 -> 7.204, 12.970 -> 11.331 ms. At 1000 actual draw calls 1598.7 -> 1302.5.
- Cast warning sigils combine 3 arcs and mage triangle; priest line marks stay in original order. Exact retained StrokeTriangles commands compare complete arrays; no layer bypass. Arc fast reuse disabled while collecting. Combined new A/B with 36 ticks x2 rendered samples/mode: 200 3.695 -> 2.941 ms / 586.2 -> 441.6 calls; 500 8.677 -> 6.551 / 1186.8 -> 811.4; 1000 13.840 -> 9.883 / 1598.7 -> 881.9; 1000 P99 19.703 -> 13.267. 45/45 frozen comparisons incl reference controls, checksum unchanged. These are fixed native-only render intervals, not real-time FPS at these counts.
- Whole body batch command cache and cooldown geometry cache rejected: 1000 mean 12.970 -> 13.049 and 13.083 ms respectively, cooldown hits only 30/1330. First experimental DLL load failed (nontrivial thread-local Godot array initialization suspected), old DLL preserved; host-owned cache loaded successfully, then removed both caches. Rejected patch preserved in raw evidence. No info ordering or production body threshold change.
- Actual maps native-only matched: 560/560 and pixels 24/24 at three states incl zoom/fraction; forest .681 -> .699 ms, entrance .686 -> .679, village .745 -> .743, gate .990 -> .989, courtyard 1.125 -> 1.104, hall 1.479 -> 1.440, boss1 1.130 -> 1.129, boss2 1.111 -> 1.077. All mean and P99 ratios within 5%/10% in this controlled A/B.
- BulletSimulation derives occupied row span during insertion, avoids redundant mask scans. 161/161 exact checks incl 24000 full capacity and moving shields; grid row queries 7892 -> 5634 mixed and 20337 -> 19869 full, identical narrow-phase candidates/tests/contact state and buffers. No separate boss physics timing gain claim.
- F5 strict 179/179, F5/F10 121/121, scale 19740/19740 and historical immutable 15/15 reference check pass. Mixed 1000/5000 case commands 230467 -> 227659 vs last visit, same checksum. No change to quality, gameplay, balance or production budgets.

## Fixed trace determinism and gate
- v4 independent run internally 8/8 but cross-build/process village start checksum differs; courtyard P99 +18.0% gate issue. Root cause of village variance: warning RNG seeded from area recruitment seed, derived from random session seed. Test-only prepare_fixture_run seeds session before map load; schema v5. Old v4 reference unchanged.
- v5 two independent processes, forward/reverse order, 32 visits, 96/96 fixture checks, 8/8 cross-process exact traces. New v5 evidence is a trace checkpoint, not a certified timing baseline. Strict same-build v5 gate: ['courtyard: p99_ms regression 16.7%']. No threshold weakened; P99 regression certification remains open. Prior v4 comparison retains its failure.
- Manual-tick MultiMesh interpolation warning persists in boss fixture. Full local integration gate and user play feel not certified.

## 30-second live
2560x1440 GL Compatibility RTX 3060 Ti/i5-12400F, uncapped, VSync off, 2s warmup +30s measured. 17/17 coverage checks, 8/8 mean >=500, 4/8 >=650, no legacy fallback. Descriptive, not matched historical workload; not minimum FPS. All sampled maxima <16.67 ms.

| Stage | Mean FPS | P99 ms | Max ms | Peak projectiles |
|---|---:|---:|---:|---:|
| forest | 733.2 | 2.376 | 4.777 | 0 |
| entrance | 926.4 | 2.259 | 4.439 | 2 |
| village | 683.6 | 4.236 | 7.309 | 2 |
| gate | 633.1 | 2.909 | 5.524 | 7 |
| courtyard | 661.0 | 2.663 | 5.215 | 21 |
| hall | 626.9 | 2.961 | 4.742 | 27 |
| boss1 | 640.9 | 4.607 | 10.075 | 582 |
| boss2 | 643.2 | 4.217 | 11.277 | 1491 |

## Remaining
Prioritize air FX ordered stroke/line runs and exact local info submission reduction, dense full active timing (200/500/1000) rather than fixed render only, boss physics and courtyard P99 attribution, independent timing gate, remaining four maps >=650, longer lifecycle/integration. Do not replace visual quality or disable effects to meet targets.
