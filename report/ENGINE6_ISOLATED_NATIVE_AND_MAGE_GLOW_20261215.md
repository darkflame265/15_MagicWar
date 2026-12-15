# Engine 6 isolated native render and ordered mage glow batch (2026-12-15)

Parent e22a2b2. Native build a030f0f1a2cff5f8 SHA256 2b9bef899be70527d2365e273f3090634ad68eb0c49ad5c8484e209a23d580e4; candidate/deployed fresh-process probes passed. Raw evidence performance_reports/isolated_native_20261215/.

## Independent raster and measured costs
Diagnostic host moves only native top-level canvas RIDs to a separate SubViewport with its own World2D; preserves hierarchy, Z and draw index, restores before shutdown. Fixture uses explicit native interpolation fractions .37/.83 and disables engine wall-clock interpolation only in the isolated test process, not production. Prior run failed forest nonempty assumption (zero presented bodies) and two boss reference-repeat checks; final valid coverage check and explicit interpolation gave 670/670 checks including 60 candidate raster comparisons across 8 authored conditions and 500/1000 dense; no gameplay checksum changes. Initial parse/property failures and all rejected runs retained. Forest empty at sampled snapshot is valid, no claimed effect exercised there. Native frozen dense1000 470 calls, info 214 and air 200 marginal, bodies 10. Independent layer CPU/GPU values are descriptive, not additive. This is per-viewport measured RS CPU/GPU plus native work, not engine-internal call stack profiling.

## Rejected architectures
- Separate health/cooldown child CanvasItem: 198/198 checks, same 600.25 mean dense calls, 8.749->8.741ms, CPU marginal mixed and adds items. Warmed switches exclude initial rebuilds; no claim that this measures full active cost. Removed.
- Bounded 32-entry ordered info packets with retained per-unit local geometry: 198/198, dense calls 600.25->388.83, cycles 1787.8M->2225.6M, mean 8.903->9.688ms. Geometry translation/assembly raises cost; removed. Raw candidate patches and test profiles preserved.
- Combined mage and undead cleric effects initial 198/198; removed undead cleric part conservatively because it would convert a separate polyline into expanded triangles and change work accounting. Final mage only combines existing AA triangle packets without changing vertices, indices, draw order or material. Uses existing shared AirStrokeRun and AaCircle helpers, exact retained StrokeTriangles. Diagnostic switch only. No changes to combat or other roles.

## Accepted matched isolated render
36 native ticks, alternating order, 144 instrumented presents per mode, 72 uninstrumented rendered intervals; both mode transitions warmed before measurement. Candidate-only native effect combines adjacent glow circles and arc triangle batch. Final 1000 mean 8.836->8.525ms, P99 11.784->10.214, calls 600.25->570.22, CPU 2.335->2.230ms. 500 mean 5.937->5.668; all map means/P99 within thresholds in final fixture. Earlier run control failures remain in raw evidence. Not equivalent to live full game FPS.

| Stage | Ref ms | Candidate ms | Ref P99 | Candidate P99 | Ref calls | Candidate calls |
|---|---:|---:|---:|---:|---:|---:|
| forest | 0.604 | 0.592 | 1.605 | 1.074 | 0.00 | 0.00 |
| entrance | 0.690 | 0.669 | 1.900 | 1.094 | 5.25 | 5.25 |
| village | 0.690 | 0.672 | 1.532 | 0.955 | 4.86 | 4.86 |
| gate | 0.858 | 0.845 | 1.992 | 1.397 | 47.92 | 47.92 |
| courtyard | 1.032 | 1.008 | 2.143 | 1.396 | 78.83 | 78.42 |
| hall | 1.528 | 1.532 | 2.401 | 2.228 | 138.14 | 137.14 |
| boss1 | 0.810 | 0.787 | 1.657 | 1.461 | 61.32 | 61.32 |
| boss2 | 0.906 | 0.922 | 1.630 | 1.403 | 73.21 | 72.46 |
| dense500 | 5.937 | 5.668 | 8.190 | 7.721 | 584.82 | 569.07 |
| dense1000 | 8.836 | 8.525 | 11.784 | 10.214 | 600.25 | 570.22 |

## Final full current gate
41/41, 83568/83568; fixed work 310/310 each repeat, immutable scale 19740/19740, 15/15 reference. Current fixed work exact state and all eight repeated; 1181 fewer native draw commands and triangle array submissions across courtyard/hall/boss1/boss2, no other counter increases. Historical references unchanged, not recertified. Headless is not release certification.
Active dense1000 82.403 FPS, P99 18.691ms, max21.005ms, 419 ticks, all visible, revived, 2s warmup +5s profiled. Previous 84.54/P99 21.073 unmatched; no causal FPS or P99 claim. 16.67ms P99 unmet.

## 30-second live

2560x1440 RTX3060Ti GL Compatibility, 2s warmup +30s per case, uncapped VSync off. 17/17 checks, 8/8 mean >=500 FPS, 6/8 >=650 FPS, no legacy fallback. Max sampled frame 12.360ms. Not a matched causal comparison.

| Stage | Mean FPS | P99 ms | Max ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 721.9 | 2.494 | 5.287 | 0 |
| entrance | 920.4 | 2.221 | 4.794 | 2 |
| village | 691.6 | 4.293 | 6.781 | 2 |
| gate | 635.4 | 2.784 | 5.754 | 7 |
| courtyard | 664.7 | 2.854 | 5.439 | 21 |
| hall | 626.2 | 2.936 | 5.532 | 27 |
| boss1 | 661.6 | 4.344 | 12.360 | 541 |
| boss2 | 660.1 | 4.235 | 9.735 | 1491 |

## Remaining
Profile actual active-frame native submission vs RS processing, especially status geometry rebuild and repeated transform uploads; target gate/hall independently by workload, not stage-specific shortcuts. Reuse isolated test for exact pixels and preserved current contract. Dense P99 <=16.67ms and all maps >=650 mean remain separate goals. No quality reduction, no new state or simulation policy. User manual play verification still separate.
