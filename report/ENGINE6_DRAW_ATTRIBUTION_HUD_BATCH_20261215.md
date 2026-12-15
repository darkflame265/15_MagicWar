# Draw attribution and disjoint HUD batching - 2026-12-15

Base 0f243c2. New native read-only diagnostic returns visible canvas RIDs by group; production renderer and simulation untouched. Final DLL built and freshly loaded 050af50f6c43ea37, SHA256 d232fb3662225c52a7ca4bb6553ddc76b07b7701c82a975625ccfb703281b525. HUD modern path groups disjoint slot shadow/base and key-plate filled polygons using original Geometry2D triangulation and vertex positions; submits key labels contiguously by shared font. Per-slot order, icon, AA outline, alpha, hover, cooldown, input and scale unchanged. Default ON. Legacy mode unchanged. No projectile, roster or balance reduction.

## Frozen draw attribution
2560x1440 GL Compatibility RTX3060Ti, VSync off, uncapped. Native owner and script layers hidden singly at frozen state and restored. 24 frames each. Initial 3D-visible render counter returned zero and was rejected; corrected to canvas counter. Counts below are marginal reductions, not additive totals. Original three frozen snapshots had 82 roster units and 18/443/648 logical projectiles (not visibility-culling counts).

| Group | Hall | Boss 1 | Boss 2 |
|---|---:|---:|---:|
| Baseline | 637 | 617 | 410 |
| hud_all | 187 | 183 | 183 |
| hud_skill | 136 | 136 | 136 |
| info | 155 | 182 | 160 |
| world_background | 151 | 2 | 3 |
| bodies | 45 | 40 | 27 |
| air | 16 | 7 | 1 |
| projectiles | 46 | 0 | 0 |
| lord_all | 0 | 185 | 17 |
| lord_tick_3 | 0 | 56 | 5 |
| lord_tick_4 | 0 | 105 | 0 |
| script_bullets | 0 | 1 | 1 |
| rings | 2 | 1 | 1 |

Boss projectile MultiMesh already renders hundreds of bullets with one draw call. No new projectile batching justified. Main contributors: shared HUD and unit info, Hall background and boss1 cue/ring. Prior rejected body/rect/FX batch paths remain unchanged.

## Accepted HUD batch
Isolated real GL subviewport 24/24, exact pixels 6/6: idle 132->107 calls, cooldown 159->134, hover/shortage 165->140, faded 165->140, larger faded 160->135, inline faded 160->148. Integrated matched 120 ticks, 360 samples per mode, rotated A/B; identical native checksum each tick. Both modes force HUD refresh at mode change, not real gameplay FPS.

| Map | Draw calls old/new | Frame ms old/new | P99 old/new | Render CPU old/new |
|---|---:|---:|---:|---:|
| hall | 628.9/603.9 | 2.569/2.497 | 4.528/4.588 | 1.502/1.523 |
| boss1 | 484.2/459.2 | 1.866/1.824 | 3.434/3.394 | 1.188/1.219 |
| boss2 | 457.2/432.2 | 1.904/1.791 | 3.407/3.236 | 1.128/1.140 |

Matched 369/369. Mean frame intervals improved in all three scenarios, but measured render CPU means slightly increased and Hall tail worsened modestly; not a whole-game causal FPS claim. Existing local unit info path compared to whole-layer diagnostic at three frozen scenes: exact same draw calls, pixel inequality in all three, restored local pixels exact. Keep original default; no new info batch activated.

## Real-time all-map
Extended bounded fixture: 2s warmup + 6s measure each map, 479-480 ticks total, scripted input and durable HP, no detailed profiler. Not matched to earlier separate runs. Boss1 peak 45 bullets differs materially from prior 533. 17/17 checks, zero legacy AI ticks. No hours-long endurance certification.

| Map | Mean FPS | P99 ms | Max ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 627.3 | 3.056 | 4.220 | 0 |
| entrance | 690.7 | 2.972 | 4.413 | 2 |
| village | 607.6 | 4.058 | 7.903 | 2 |
| gate | 518.4 | 3.695 | 4.858 | 7 |
| courtyard | 469.1 | 3.975 | 8.182 | 14 |
| hall | 321.7 | 6.247 | 7.968 | 27 |
| boss1 | 478.2 | 5.683 | 7.838 | 45 |
| boss2 | 495.1 | 5.466 | 8.069 | 741 |

500 FPS per-map target remains unmet. No new export or manual acceptance. HUD size, scale, occlusion and F5/F10 settings tests 242/242. Common HUD test 75/82; identical seven precision marker/motion policy assertions fail with new grouping disabled; no tests weakened. Historical knight afterimage issue not rechecked here. Final strict route 179/179, F5/F10 parity 93/93, all seven native maps. Existing knight afterimage failure not retested.

Remaining: exact AA stroke batching or equivalent pixel-verified geometry for Hall exit markings, unit info cooldown rings, boss cue/sigil (avoid rejected old global layer/rect/pose batches); repeated longer controlled runs. Keep user editor and unrelated files. Raw evidence: performance_reports/draw_attribution_20261215.

## Final detailed world attribution

- hall: baseline 637, floor/markers/props marginal calls [0, 151, 0].
- boss1: baseline 617, floor/markers/props marginal calls [2, 0, 0].
- boss2: baseline 410, floor/markers/props marginal calls [3, 0, 0].

Detailed attribution 12/12. Final strict native route 179/179, practice parity 93/93.
