# Engine 6 air FX and shield direction reuse (2026-12-15)

Parent f4dfe59. Native build 9cc82b8f49b77487, SHA256 ec037621f674bed4028c50e97ea2260aa69b9e531dc8fd4e060bee93dc19df9d. Candidate and deployed DLL fresh-process probes passed. Raw evidence performance_reports/air_info_20261215/.

## Accepted changes
- Same-width/color ordered multiline runs for sword trails, heal motes, fall dust; contiguous AA stroke runs for mage charge arcs, giant sweep, stun. Preserve retained semantic commands and primitive order. No effect or gameplay removal. Initial dense 4-mode comparison 45/45 pixels including controls: air-only mean 2.716 -> 2.557 ms (200), 6.040 -> 5.605 (500), 9.380 -> 8.589 (1000); calls 881.9 -> 720.2 at 1000. Final two-mode test 27/27 exact including controls, 36 ticks and 72 rendered intervals per mode. Same new-code reference switch, not historical binary.
- Final dense rerun:

| Units | Reference ms | Air runs ms | Reference calls | Air calls |
|---:|---:|---:|---:|---:|
| 200 | 3.533 | 3.292 | 441.6 | 411.9 |
| 500 | 6.137 | 5.616 | 811.4 | 724.6 |
| 1000 | 9.670 | 8.659 | 881.9 | 720.2 |

- Rejected local-info style cache: 1000 builds 72000 -> 9000, hits 63000 but native cycles increased in isolation. Rejected combined health/cooldown triangles: 1000 calls 881.9 -> 864.9 in isolation, when air runs enabled 720.2 -> 703.2 but mean 9.183 -> 9.266 ms and mixed costs. Both removed; candidate patches and logs preserved. No health quality/order change.
- Shield incoming direction reused lazily per projectile sweep. 163/163 checks incl 24000 full capacity. Full fixture directional tests 4566, builds 1665, hits 2901; exact damage/contact/buffers and all existing operation counters. No claim of whole boss physics speedup.
- Final map native-only A/B 560/560 checks, 24/24 pixels, zoom/fraction. Forest .727 -> .721 ms, entrance .660 -> .653, village .792 -> .810, gate 1.134 -> 1.120, courtyard 1.161 -> 1.188, hall 1.551 -> 1.568, boss1 .929 -> .939, boss2 1.020 -> 1.011. All comparable mean/P99 within gate limits; mixed whole-frame result. F5 179/179, F5/F10 121/121, scale 19740/19740 with immutable 15/15 reference check. Local gate adds inserted row span and shield direction fixtures; helper tests 3/3, registration check pass. Full local gate not run.

## Actual dense active sample
2560x1440, 2s warmup +5s profiled sample, actual roster/skills/revival, all visible, individual at 200/500, existing batch at 1000. Current FPS 279.60 /145.88 /82.54, P99 6.728/12.482/19.101ms, max 7.793/17.033/21.064ms. 420/419/420 ticks. Previous unmatched 247.53/106.96/52.27 FPS; not matched causal improvement. 1000 mean >60, tail still below 60 on some frames.

## Tail and fixed trace
Courtyard 8s+2 warmup detailed diagnostic: 618.56 FPS, P99 2.918, max 4.415ms; slowest row process_cpu 1.551, engine6_present 1.026 (nested), physics_total .478, renderCPU .813, GPU .454 (offset scopes). Multiple costs and unaccounted interval; cannot uniquely identify prior cross-process P99 variance. Boss2 634.84 FPS, P99 3.747, max 5.997, peak1517; worst physics2.040, process1.414, native present .982; another physics3.009 incl boss_logic1.360. bullet_update mean .138 P99 .230 vs boss_logic mean .104 P99 1.076. 13/13, no frames >16.67.
Independent v5 fixed trace 48/48, all eight matched to immutable v5 reference, strict gate 0 issues. Earlier same-build courtyard failure preserved in prior report; not proof of permanent elimination.

## 30-second live
2s warmup +30s sample each, 2560x1440 GL Compatibility RTX3060Ti/i5-12400F, uncapped VSync off, no legacy fallback. 17/17 checks, 8/8 mean >=500, 6/8 >=650. All max <16.67ms. Existing manual-tick boss MultiMesh warning remains. Descriptive, not matched historical live FPS.

| Stage | Mean FPS | P99 ms | Max ms | Peak projectiles |
|---|---:|---:|---:|---:|
| forest | 733.0 | 2.400 | 4.598 | 0 |
| entrance | 939.4 | 2.031 | 3.760 | 2 |
| village | 703.0 | 3.884 | 8.912 | 2 |
| gate | 645.8 | 2.616 | 4.240 | 7 |
| courtyard | 668.5 | 2.632 | 4.118 | 21 |
| hall | 629.7 | 3.048 | 5.164 | 27 |
| boss1 | 668.8 | 4.440 | 13.506 | 504 |
| boss2 | 654.9 | 4.365 | 8.509 | 1491 |

## Next
Gate and hall remain below 650 mean. Prioritize their residual attack/overlay submission and actual tail attribution; boss action/sync costs; dense 1000 P99; local info alternative only with exact pixels and demonstrated cost improvement; full integration and longer lifecycle. No timing threshold relaxed. Actual manual play remains user verification.
