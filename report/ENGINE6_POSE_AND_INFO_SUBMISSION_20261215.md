# Engine 6 pose submission and constant cooldown background (2026-12-15)

Parent ef7f17b. Native build a9730fea1973b9e8 SHA256 af044249c6f037d736039e3bbbc7ca8bb16b3802ed1803801f35f3084622c619. Candidate and deployed fresh-process probes passed. Raw evidence: performance_reports/pose_submit_20261215/.

## Production changes
- Skip the unused generic basis construction when an authored giant/knight/human infantry pose, fall, or grave unconditionally replaces it. Skip first sector calculation where only the final authored sector is consumed. Avoid idle sine for nonmoving generic poses, where the value is unused. Preserve animation, transform submission and depth ordering, original hit offset and final transform math. Diagnostic toggle defaults ON. No stage-name policy or gameplay changes.
- Host-owned immutable exact AA cooldown background (center 0,-32, radius 7, same ink) reused with packed-array copy-on-write only for matching local zero offset and both existing AA batching paths. Other hit offsets keep the original path. Dynamic foreground arc geometry unchanged. Clear on native render cleanup. No static/thread-local Godot array or quantization. Diagnostic toggle defaults ON.
- Optional detailed native per-unit scopes split pose (including authored giant/fall effects), body submission, local info, live FX. Enabled only with explicit work profiling; clock-call overhead included, partial nested scopes not additive. Not internal Godot engine call-stack profiling. Actual live tail measured separately.

## Paired isolated acceptance
Same snapshot, explicit native fractions, separate viewport; 670/670 checks. Preserve accepted mage glow batch and pinned current baseline. All final mean/P99 within 5%/10% thresholds. 144 instrumented warmed presents and 72 rendered samples per mode. 1000 overwritten base skips 14400; render commands, transforms and coverage unchanged. Dense mean 8.665->8.916ms (+2.9%), P99 12.154->11.988; cycles 1719.19M->1710.86M. Timing not a clear overall win; retain exact computation elimination, do not claim causal full-game improvement. Warmed paired path did not exercise background rebuilds (0 hits) so added a separate direct regeneration fixture.

| Stage | Ref ms | Candidate ms | Ref P99 | Candidate P99 | Skipped base transforms |
|---|---:|---:|---:|---:|---:|
| forest | 0.637 | 0.591 | 1.886 | 1.054 | 0 |
| entrance | 0.665 | 0.633 | 1.607 | 0.942 | 0 |
| village | 0.716 | 0.706 | 1.452 | 1.323 | 0 |
| gate | 0.897 | 0.890 | 2.046 | 1.618 | 1152 |
| courtyard | 1.019 | 1.015 | 1.724 | 1.648 | 432 |
| hall | 1.603 | 1.587 | 2.616 | 2.736 | 720 |
| boss1 | 0.782 | 0.775 | 1.612 | 1.000 | 144 |
| boss2 | 0.904 | 0.874 | 1.551 | 1.464 | 144 |
| dense500 | 5.699 | 5.703 | 9.097 | 8.343 | 7200 |
| dense1000 | 8.665 | 8.916 | 12.154 | 11.988 | 14400 |

## Detailed submission scope attribution
48 presentations on advancing snapshots per case, opt-in instrumented. Millions of CPU cycles. Scope overhead and unmeasured paths remain; this is not live frame P99 attribution.

| Stage | Pose | Body | Info | Live FX | Whole present |
|---|---:|---:|---:|---:|---:|
| gate | 1.89 | 1.64 | 5.23 | 1.36 | 16.30 |
| hall | 2.88 | 2.43 | 10.86 | 8.26 | 48.80 |
| dense500 | 17.19 | 14.67 | 53.10 | 98.08 | 463.87 |
| dense1000 | 35.66 | 23.47 | 111.84 | 211.85 | 776.53 |

## Constant background regeneration acceptance
32 real mage/warrior units, real cooldown timers, 80 advancing ticks. Force same local geometry rebuild in both modes using existing stroke batching switch; alternate order. Same simulation checksum, exact raster across four snapshots and two fractions. 151/151 rendered, 127/127 headless. 2398 candidate background uses, reference 0; identical 6316 commands, 1380614 vertices, 3982818 indices. This is a component stress test, not natural full-game frequency. Added mandatory headless fixture to local gate.
- Rendered: cycles 239.88M -> 231.17M; mean 1214.4 -> 1167.7 us, P99/max (80 samples) 1810 -> 1590 us.
- Headless: cycles 108.79M -> 102.35M; mean 551.0 -> 522.6 us, P99/max (80 samples) 759 -> 714 us.

## Final gate and live results

Full current gate 42/42, 83695 checks, both fixed-work repeats 310/310, scale 19740/19740 with pinned reference. No work regression; same 1181 fewer commands versus current reference as parent, not an additional command reduction. Historical reference unchanged and not recertified.
Actual detailed live gate/hall (8s+2s warmup) mean native present .214/.342ms, physics .168/.184ms, RS CPU .764/.871ms, RS GPU .445/.451ms. Scopes overlap and RS timing may be from offset frames. Slowest gate 4.309ms, hall 5.298ms; hall process 1.477ms includes present 1.090ms. Dense1000 80.321 FPS, P99 18.484ms, max20.032ms, 420 ticks, all visible, revived. Prior 82.403/18.691/21.005 unmatched; no demonstrated whole-game gain. P99 target unmet.

30s live 2560x1440 GL Compatibility RTX3060Ti, uncapped VSync off, 2s warmup per case. 17/17 fixture checks; 8/8 >=500, 3/8 >=650, no legacy. Maximum sampled frame 15.961ms. Boss MultiMesh interpolation warning remains in manual-tick fixture. Not matched causal comparison; worse observed means than parent across multiple stages, including different boss1 peak projectile count 777 vs 541. Do not claim a live speedup.

| Stage | Mean FPS | P99 ms | Max ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 689.6 | 2.734 | 4.519 | 0 |
| entrance | 927.8 | 2.213 | 4.733 | 2 |
| village | 660.5 | 4.377 | 7.895 | 2 |
| gate | 617.1 | 2.975 | 4.858 | 7 |
| courtyard | 642.6 | 2.903 | 4.936 | 21 |
| hall | 612.1 | 3.115 | 5.932 | 27 |
| boss1 | 592.4 | 5.219 | 15.961 | 777 |
| boss2 | 593.9 | 4.868 | 8.465 | 1508 |

## Remaining
Priority: matched live workload comparison against parent and opt-in profiling overhead isolation before further changes; check whether the small exact savings survive live render workload and revert only attributable regressions. Investigate RS CPU via controlled command/geometry submission, health/cooldown rebuilds and air FX; do not continue speculative micro-caches. Gate/hall 650 and dense P99 <=16.67ms remain unmet; other live scenarios also missed 650 this run. Preserve quality, pinned references and common capability-based paths. Manual user play remains pending.
