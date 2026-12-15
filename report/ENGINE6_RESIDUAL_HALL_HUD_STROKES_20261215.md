# Residual Hall draw attribution and HUD key stroke batching - 2026-12-15

Base 28f78cf. Frozen Hall 373 actual canvas draw calls; marginal hidden groups HUD162 (skill111), native unit info65, native projectiles/traces46, bodies45, air16, warnings13, world background2. Prior exit/marker bottleneck resolved in this sampled state. Counts are not additive; unchanged checksum and restored373.

Accepted: use existing AA stroke batch for seven disjoint key borders in the modern grouped HUD path. Original color, width, polygon order, key labels, alpha, input area preserved. Default ON; reference batch_slot_strokes=false. Standalone 24/24, six exact pixel pairs, actual calls -20 in each. Inline fallback also exact.

Rejected: consecutive live native arc groups (giant sweep, cast sigil, mage charge, stun) reduced calls but combined Hall mean/tail worsened; isolated comparison Hall 1.819->1.861ms, calls348.85->341.81, late viewport mismatches courtyard and Hall (cause not isolated). Removed source changes and rebuilt original native source. DLL first deployment was locked during a test; retry succeeded, then final restored build d818113edd45f83f fresh process verified SHA256 1d465c182f6b27461933ba455916c0fbf629c99e387e6184566b884a9f7e6bf7. Same source/build ID as base, binary rebuilt. Prior rejected rectangle batching not reactivated; no new health-bar or projectile path accepted.

## Matched HUD-only comparison

120 fixed physics ticks, 360 timed intervals per mode/map, alternating order, same snapshot checksum. 992/992 checks, 16/16 exact full-screen pixel pairs (initial and late). 2560x1440 GL Compatibility RTX3060Ti. Forced HUD redraw on mode transition in both modes. Not live FPS.

| Map | Actual calls ref/new | Mean ms ref/new | P99 ms ref/new |
|---|---:|---:|---:|
| forest | 192.0/172.0 | 1.072/1.042 | 2.506/2.172 |
| entrance | 204.6/184.6 | 1.048/1.019 | 1.870/1.647 |
| village | 257.2/237.2 | 1.223/1.214 | 1.901/2.083 |
| gate | 257.1/237.1 | 1.309/1.292 | 1.924/2.210 |
| courtyard | 383.7/363.7 | 1.604/1.603 | 2.640/3.032 |
| hall | 368.9/348.9 | 1.753/1.736 | 2.795/3.028 |
| boss1 | 331.5/311.5 | 1.391/1.358 | 2.353/2.193 |
| boss2 | 329.7/309.7 | 1.444/1.449 | 2.475/2.927 |

Mean improved seven maps, boss2 slightly worse; P99 mixed (Hall2.795->3.028). Acceptance based on exact outputs and uniform 20 actual draw call reduction, modest mean gain, not universal tail improvement.

## Extended live sample

2s warmup +12s measurement per map, 839-840 ticks, scripted durable HP, uncapped, detailed profiler off. 17/17 and no legacy ticks; 7/8 average >=500 FPS. MultiMesh physics interpolation warning once in manual-tick boss2 fixture; not proof of production defect or fixed issue. No frame exceeded16.67ms in this sample. Not long-duration certification.

| Map | Mean FPS | P99 ms | Max ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 747.6 | 2.322 | 4.816 | 0 |
| entrance | 914.1 | 2.103 | 3.677 | 2 |
| village | 679.7 | 4.386 | 7.288 | 2 |
| gate | 574.7 | 3.566 | 4.733 | 7 |
| courtyard | 564.6 | 3.522 | 5.998 | 14 |
| hall | 473.4 | 4.293 | 6.730 | 27 |
| boss1 | 576.4 | 5.665 | 10.373 | 497 |
| boss2 | 571.6 | 4.880 | 11.203 | 741 |

## Hall detailed tail diagnostic
8s sample after 2s warmup, profiler enabled, 443.5 FPS, P99 4.122ms, max5.705ms, 6/6. Native present mean .601ms P99 1.626ms max2.031ms; process mean .778ms P99 1.892ms max2.471ms. Slow samples frequently carry native present 1.06-2.031ms (nested in process), render CPU .883-1.788ms, GPU .382-.619ms in top four. Physics scopes much smaller in these examples; timing intervals are not necessarily coextensive and nested scopes must not be added. Does not establish exact causes or eliminate spikes. Next focus fixed-work native present attribution during active projectile/info/body updates, not previously rejected triangle conversion.

HUD size and input 242/242; F5/F10 parity 93/93. Earlier common HUD and knight afterimage failures not retested; no full release gate or export. User editor, save and nine preexisting unrelated untracked files preserved. Raw logs/JSON and rejected patch/test fixtures in performance_reports/residual_20261215.
