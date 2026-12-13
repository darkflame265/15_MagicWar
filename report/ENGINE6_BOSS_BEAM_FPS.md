# Rendered boss performance after beam rebalance (2026-12-13)

User explicitly ended DBD mode and requested FPS measurement. RTX 3060 Ti, Godot 4.7.2 OpenGL Compatibility, 1920x1080 window and viewport, VSync off, FPS cap 0. Existing Godot editor remained open; no other processes were modified. Integrated local project at 50c6c33 with unrelated pending changes, not a clean checkout. No production gameplay code changed during measurement.

## Real-time native combat (8 s each, 77 durable fixture allies, forced initial beam)
| Phase | Average FPS | Warning FPS | Beam FPS | Other combat FPS | P99 frame ms | Peak projectiles | Native ticks |
|---|---:|---:|---:|---:|---:|---:|---:|
| 1 | 579.23 | 672.15 | 640.37 | 558.40 | 4.181 | 17 | 480 |
| 2 | 636.96 | 596.40 | 549.01 | 664.14 | 3.704 | 1242 | 481 |

Both completed with zero legacy AI ticks. First run phase 1 also yielded 582.34 FPS overall, 524.31 during beam, 487 peak projectiles; phase 2 setup failed then and was corrected by explicitly completing the real awakening. Random attacks differ between samples; do not infer a causal phase-to-phase FPS difference. Fixture HP is durable; not a full normal campaign fight.

## Matched same-scene reflection cost
Same phase 2 frozen snapshot (77 allies, 118 bullets), same camera/clock and native checksum, alternating AB/BA blocks, 480 rendered samples and 720 CPU trace samples per mode.
| | 3 direct segments | 6 reflected segments |
|---|---:|---:|
| FPS | 725.06 | 654.92 |
| Mean frame ms | 1.37919 | 1.52690 |
| P99 frame ms | 2.634 | 3.094 |
| Mean beam trace CPU ms | 0.02373 | 0.04220 |

Reflection reduced matched render throughput by 9.67%, adding 0.148 ms per frame and 0.0185 ms per isolated beam trace. This is a same-build direct control, not a full historical-commit A/B. It does not isolate GPU vs draw submission CPU or ally escape search costs. No sustained dense barrage, full workload gate or release FPS certification was performed. Visual readability has not been inspected; optional captured image was not used for conclusions.

Reproduce: python tools/run_quiet.py --allow-gui --timeout 65 --log performance_reports/quiet/boss_beam_fps_probe.log godot -- --script res://tests/boss_beam_fps_probe.gd -- --dev-maps
Raw successful run: report/engine6_evidence/boss_beam_fps_20261213.json; original logs performance_reports/quiet/boss_beam_fps_probe.log and boss_beam_fps_phase2.log.
