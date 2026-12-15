# Engine 6 current campaign contract and residual candidate verification (2026-12-15)

Parent 9919cb3. Final build aec83c2a2460dbcc SHA256 ba54e640c8343d55423d3c7e751de22e2bde4ac2f3ce0edc77fed88ea5a6ca4d; fresh process probes passed. Native sources restored byte-for-byte to tracked parent content after candidate rejection. No new production rendering optimization selected. Raw evidence: performance_reports/current_contract_20261215/.

## Current fixed-work contract
- Explicit version current_campaign_20261215_v1, pinned LF-normalized reference SHA256; source 9919cb3 / 98a82acedd8b080a. Created from the prior exact independently repeated current_seeded workload, not from the candidate. Keep historical v1 and accepted reference immutable.
- Default local gate runs all 41 functional fixtures, immutable scale reference, two forward/reverse current work runs, exact state/coverage and non-increasing work, auxiliary wall/sprite and recovery counters, shield term coverage. Historical strict comparison remains an explicit --historical option; not claimed to pass, and not rerun here. No automatic reference updates. Python helper tests 6/6.
- Final one-pass integrated gate 41/41, 83568/83568 checks; current fixed work 310/310 each visit, all eight states/counts exactly repeated and zero changes against pinned current reference. Scale reference 15/15, 19740/19740 checks. Full result retained in engine6_evidence/engine6_current_gate_aec83c2a.json. Headless pass is not GPU or release certification.

## Residual render audit and rejected candidates
- Frozen A/A and layer restore 33/33, gate/hall/dense1000; dense 633 canvas calls, marginal info 214, air 200, warnings 30, underlay 12, body 10. Marginal hidden groups not additive timing.
- Snapshot-owned info style cache (1573b8c251522a9e) reduced builds 160000->40000 but native cycles 2597.9M->2607.8M and failed whole-scene pixel checks (six failures, 186 checks). Cause not uniquely established, no default activation. Removed source and archived patch/profile/log.
- Collected AA stroke paths on stack and two ordered equal-width/color cleric cross segments (3c3c491d46e171c6). Dense 45/45 comparisons including reference controls. Combined mean intervals 200 2.592->2.600 ms, 500 6.033->5.816, 1000 8.254->8.256; 1000 P99 13.219->10.410ms, API draw commands 55034->53892 across 72 profiled presents, measured canvas calls unchanged 720.17. Candidate-only native cycles 996.4M->982.3M. Not a confirmed full-game speedup.
- Full-map combined candidate first visit: 24/24 candidate pixels, one failed boss1 reference control; forest P99 2.750->3.449ms (no candidate work). Independent reversed seeded visit: one failed courtyard reference control, boss2 P99 2.058->2.997ms. Both full map tests 560 checks with failure. These do not establish a causal visual bug or speed regression but prevent certification under common contract. Both candidates removed; no quality/order changes. Rejected patches and profiles archived in raw evidence.
- Final active dense1000: all 1000 presented, existing production batch, 419 ticks, revived, 2s warmup+5s profiled sample. Mean 84.541 FPS, P99 21.073ms, max 23.488ms. Previous 83.54/18.684/21.094 unmatched; not a causal improvement, 16.67ms P99 target unmet.

## 30-second live

2560x1440 RTX3060Ti GL Compatibility, 2s warmup +30s per case, uncapped VSync off. 17/17 coverage checks, 8/8 mean >=500 FPS, 6/8 >=650 FPS, no legacy fallback. All sampled maxima below 16.67ms. Not a matched causal comparison.

| Stage | Mean FPS | P99 ms | Max ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 734.9 | 2.509 | 3.978 | 0 |
| entrance | 943.4 | 2.148 | 4.587 | 2 |
| village | 699.8 | 4.380 | 8.841 | 2 |
| gate | 639.6 | 2.638 | 4.262 | 7 |
| courtyard | 661.2 | 2.686 | 5.088 | 21 |
| hall | 630.2 | 2.974 | 5.633 | 27 |
| boss1 | 656.9 | 4.387 | 11.473 | 880 |
| boss2 | 654.5 | 4.295 | 12.411 | 1491 |

## Remaining
No accepted new renderer optimization in this task. Stabilize isolated native-only raster control (avoid unrelated HUD/world/clock layers), quantify actual RenderServer CPU submission per primitive, then evaluate a genuinely different ordered info/air packet architecture. Dense P99 remains above 16.67ms; do not disable effects or alter content to meet targets. Keep current reference pinned and historical evidence intact.
