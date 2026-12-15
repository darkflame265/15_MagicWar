# Active native FX and historical regression comparison - 2026-12-15

Base 4341986. Accepted: exact ranged warning packet reuse by immutable native snapshot ownership/tick, view and warning limit. Original selection order, line widths, colors, draw order, and active unit interpolation unchanged. No AI, collision or balance edits. Default ON; explicit diagnostic reference. Focused native canvas 40/40, seven exact pixel pairs including limit and view changes. Four alternating fixed-work runs: 480 presentations/mode, packet builds 480->0, vertices 44160->0, native present cycles 114845708->109331534 (-4.80%), identical draw commands 3840, no whole-game FPS causality. Final build 204a006b183dd51a freshly loaded, SHA256 ef5e6d082e52d4175630edf706717f00f459a8a7dad1387f8dd079b1a1d7482e. F5 strict native owner 179/179, F5/F10 parity 93/93.

## Rejected experiments
Four modes across eight maps, 96 ticks, 480 timed render intervals/mode/map. Sword group culling had zero skips even in attempted zoom fixture. Adaptive direct emission reduced stored overlay commands at gate 71564->25412, courtyard 45650->20349, Hall 44981->35699 but whole frame mean/tail inconsistent and hardware draw calls unchanged. Combined whole-screen pixel acceptance 14/30; differences also occurred when no command was culled, so root cause is not isolated. Rejected both, removed from source and final DLL; evidence patch and test in ignored report directory. No assertion weakened.

## Historical comparison
Isolated worktree 18e8f74 with its tracked DLL, and current 4341986 with experimental switches off (diagnostic build c12f7c9080ed0788). Not the precise historical local binary from Dec 12. Identical copied fixture, 180 physics ticks, first 60 warmup, 4 renders/tick, 480 measured intervals, 2560x1440 GL Compatibility RTX3060Ti, uncapped VSync off, detailed profiler off. 24/24 each; same initial roster per map but full traces mismatch all eight. Single sequential launch per version, no thermal/clock causal conclusion. FPS below is reciprocal of fixed render interval, not actual real-time gameplay FPS.

| Map | Old fixed FPS | Current fixed FPS | CPU old/new ms | GPU old/new ms | Draw calls old/new | Peak bullets old/new |
|---|---:|---:|---:|---:|---:|---:|
| forest | 597.3 | 622.3 | 0.786/0.839 | 0.496/0.539 | 306.3/311.3 | 0/0 |
| entrance | 630.7 | 697.1 | 0.773/0.825 | 0.496/0.551 | 298.1/303.3 | 2/2 |
| village | 484.8 | 647.0 | 0.951/0.853 | 0.531/0.503 | 355.4/349.7 | 1/2 |
| gate | 587.2 | 545.6 | 0.849/0.977 | 0.598/0.510 | 267.7/353.9 | 6/8 |
| courtyard | 441.9 | 449.1 | 1.122/1.239 | 0.532/0.535 | 406.5/504.2 | 8/15 |
| hall | 355.2 | 309.1 | 1.327/1.727 | 0.558/0.607 | 501.5/628.8 | 8/27 |
| boss1 | 546.2 | 368.8 | 0.911/1.630 | 0.504/0.556 | 335.3/627.1 | 443/516 |
| boss2 | 597.1 | 491.7 | 0.837/1.141 | 0.537/0.603 | 293.8/455.3 | 924/668 |

Old Hall ~355 FPS rather than earlier ~642 record. Cannot assign full historical drop to new code. Hall/boss1 render CPU and draw-call increases are stronger signals than GPU, but workloads differ. Village improved descriptively; no new prop/actor algorithm accepted this step (prior rejected experiments not repeated).

## Final real-time fixture
2s warmup + 2s measurement, scripted input, durable HP, same renderer/window, detailed profiler off, final DLL and production flags. 17/17, zero legacy AI ticks. Not matched cross-run performance; 500 FPS per-map gate unmet.

| Map | Mean FPS | P99 ms | Peak bullets |
|---|---:|---:|---:|
| forest | 678.4 | 2.417 | 0 |
| entrance | 795.6 | 2.356 | 2 |
| village | 537.8 | 4.911 | 2 |
| gate | 565.8 | 2.986 | 6 |
| courtyard | 483.7 | 4.060 | 7 |
| hall | 258.8 | 7.116 | 27 |
| boss1 | 484.9 | 5.552 | 533 |
| boss2 | 505.6 | 5.184 | 741 |

Remaining: actual dense moving overlay and boss render-server draw-call attribution, long repeated matched workload, village props/actors only with a new proven opportunity, prior knight afterimage failure not re-tested here, release/manual gate. No export. Existing editor and unrelated user files preserved. Isolated historical worktree left for reproducibility.

Raw evidence: performance_reports/active_fx_20261215. Reproduction: tests/engine6_ranged_warning_packet_test.gd, tests/engine6_historical_compare.gd in both versions, tests/engine6_dynamic_retention_profile.gd --dev-maps --live-only.
