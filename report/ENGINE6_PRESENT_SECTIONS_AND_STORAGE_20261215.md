# Native present section profiling, storage and HUD packet reuse - 2026-12-15

Base 8678842. Preserve C++ campaign ownership and existing rendering order, colors, antialiasing, interpolation, unit and projectile state. No simulation, roster, resolution or FPS cap change. Build 7a48bf503d400d41 fresh process verified; SHA256 5f3e8e9893336440b8ebd7143e0c964865aa35cdd588d5d04d94f60828bb01b2.

## Accepted changes and exact diagnostics

- Native per-sprite base Transform2D basis retained only when original rotation and mirror match exactly. Origin updated from the current interpolated point. Final special/transition transform and slot property equality checks unchanged. Reference set_present_storage_optimizations(false).
- Native AA stroke generation writes the same core/left/right vertices, colors and ordered triangle indices directly into final packed arrays, using ptrw after resize instead of per-index append. Reference preserves original intermediate-array construction. No triangle count reduction intended.
- Flame fan trace: nine original AA line segments in their original order, single multiline command with the same width/ink. Reference set_flame_multiline(false). No general projectile geometry or collision changes. Eight exact rendered pairs, 116/116 checks, 73 native projectiles, view/culling/trace overlaps. Submission example 47->31 (two visible flame traces), actual canvas draw calls unchanged 10->10.
- Exact one-entry HUD key packet by row and border colors. Reuse fill/outline arrays and key positions; all labels, tooltip, cooldown and input remain unchanged. Reference reuse_key_geometry=false. 25/25, six exact pixel pairs including inline/hover/fade/scale. 100 real callbacks each in ABBA sequence, 95599/63501/61468/93263 usec (whole HUD draw callback); 100 hits in each enabled pass. No draw-call change.
- Native storage isolated 32/32, five exact rendered pairs. 120 active ticks, 480 presents per mode, cycles101327352->96758181 (-4.5%), basis builds1440->8/hits1432. Small render command and geometry input count differences due to retained commands and alternating first mode; not an identical command count or measured FPS claim.
- Optional native present sections use existing ThreadWork counters only when both work profiling and section profiling enabled. Coarse setup/unit traversal/underlay-rings-warnings/attack/finish intervals. Unit traversal includes local HP/cooldown and effects, not merely sprite transforms. No production per-unit timing probes.

## Combined world comparison and control limitation

120 fixed ticks, 360 rendered intervals/mode/map, mode order alternated; additional independent 60-tick/240-presentation native section sample per mode. 2560x1440 GL Compatibility RTX3060Ti. First integrated fixture 1472 checks with failures: all initial images exact, late gate/Hall/boss1 differed and boss2 mean call count 304.461->304.467 violated strict <=. Whole-scene fixture not a passing parity gate; do not treat timings as proof of total FPS gain. Original failed script and logs preserved under performance_reports/present_20261215.

New independent native-only frozen comparison forces existing info geometry rebuild in both modes; 24/24 exact candidate/reference and repeat-reference pairs across eight maps at three active snapshots, 80/80 checks, unchanged checksums. World control repeated old mode before switching: gate and Hall first reference differed from second reference, while stable reference/candidate/reference-return/candidate-repeat exact; boss1/boss2 exact throughout. All four isolated HUD-only refresh comparisons exact. This supports preserving separately verified changes; does not prove the exact source of every original whole-scene difference.

| Map | Mean frame ms ref/new | P99 ms ref/new | Native cycles M ref/new | Base transform builds ref/new |
|---|---:|---:|---:|---:|
| forest | 1.062/1.107 | 2.114/2.334 | 0.944/0.943 | 0/0 |
| entrance | 0.991/0.981 | 1.657/1.691 | 2.079/1.976 | 1680/9 |
| village | 1.254/1.245 | 1.985/2.034 | 2.597/2.469 | 3120/34 |
| gate | 1.315/1.299 | 2.306/2.021 | 51.594/47.993 | 13200/459 |
| courtyard | 1.564/1.585 | 2.476/2.718 | 54.997/49.217 | 16080/266 |
| hall | 1.690/1.712 | 2.628/2.682 | 315.882/309.802 | 19680/640 |
| boss1 | 1.362/1.346 | 2.112/2.015 | 89.859/80.697 | 19680/1659 |
| boss2 | 1.385/1.380 | 2.598/2.295 | 69.856/66.543 | 19680/1685 |

## Hall section attribution

Instrumented native-only workload after the matched render section, 240 presentations/mode. Includes rendering-server submission and diagnostic clock costs; not GPU draw calls, not percentage of overall frame time. No flame traces in this authored fixed Hall sample.

| Section | Ref cycles M | Candidate cycles M |
|---|---:|---:|
| setup | 49.162 | 45.340 |
| units | 60.867 | 53.913 |
| underlay_rings_warnings | 18.650 | 18.162 |
| attacks | 186.682 | 191.792 |
| finish | 0.270 | 0.340 |

Total present 315.882->309.802M cycles; unit traversal 60.867->53.913M; attacks remain dominant. Mean whole-frame Hall interval worsened slightly in original combined test. No claim that the small native work reduction alone reaches 500 FPS. Future optimization target: isolate native projectile/trace type and submission/clear costs; no revival of rejected global body/health rectangle batches.

## Final extended real-time sample

2 seconds warmup + 30 seconds measurement per scenario (240 seconds measured total), 1919-1920 ticks, ordinary accumulator, scripted player input and durable HP, detailed profiler off, 2560x1440 uncapped VSync off. 17/17 coverage, zero legacy AI ticks. All eight averages >=500 FPS in this run; no sample exceeded16.67ms. Separate earlier 12s results are not matched workload. The manual-tick MultiMesh interpolation warning appeared again in the boss fixture; no production defect resolution claimed. Not an hours-long or player acceptance test.

| Map | Mean FPS | P99 ms | Max ms | Peak bullets | Samples |
|---|---:|---:|---:|---:|---:|
| forest | 726.3 | 2.557 | 4.903 | 0 | 21790 |
| entrance | 953.9 | 2.086 | 4.820 | 2 | 28616 |
| village | 699.8 | 3.679 | 7.090 | 2 | 20995 |
| gate | 572.7 | 3.410 | 5.190 | 7 | 17183 |
| courtyard | 543.9 | 3.943 | 6.622 | 21 | 16317 |
| hall | 511.9 | 4.006 | 6.076 | 27 | 15356 |
| boss1 | 585.0 | 4.880 | 11.535 | 533 | 17551 |
| boss2 | 593.7 | 4.833 | 9.464 | 1491 | 17812 |

Strict owner179/179; F5/F10 parity93/93; HUD size/input242/242. Final build deployed and freshly loaded, source and DLL match. Existing editor not closed; restart if loaded ID differs. Existing prior knight-afterimage and common HUD policy failures not retested. No full release gate/export or hours-long stability guarantee. Preserve nine unrelated untracked user files. Raw logs, isolated JSON, original failed combined fixture and world control fixture in performance_reports/present_20261215. Reproduce passing native/attack/HUD tests in tests/engine6_present_storage_test.gd, engine6_present_attack_packet_test.gd, engine6_native_frozen_profile.gd, engine6_hud_key_packet_test.gd; final real-time option --dev-maps --live-only --extended-live.
