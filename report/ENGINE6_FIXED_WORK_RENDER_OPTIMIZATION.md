# Engine 6 fixed-work render and buffer optimization
2026-12-12. Local changes on current uncommitted tree. No unrelated edits reverted. Current defaults: compact projectile capacity ON; indexed scenery candidates ON; rectangle triangle batching OFF; lazy ring writes OFF. Preserve previous accepted portal/actor/shield paths and all unit visuals; never revive Iron Will.

## Rectangles: rejected
Ordered contiguous overlay rectangles converted to indexed triangles without reordering, crossing transforms, or changing alpha. Real pixel pairs at four fractions exact; fixed-work both orders exact state and counters. Boss2 107371->45024 draw commands, boss1 61295->28749, Hall 58455->27907, courtyard 28635->18068. But new triangle inputs and CPU preparation increased; original strict counter gate correctly rejected 21 increased triangle counters, no waiver/rebaseline. Matched rendered 2912 checks, 600 samples/mode, all 8 rows slower. Keep disabled.
| Map | FPS ref/candidate | CPU cycles ref/candidate (million) | Canvas draw calls ref/candidate | P99 ms ref/candidate |
|---|---:|---:|---:|---:|
| village | 439.43/432.71 | 25.82/61.77 | 295.36/295.36 | 3.732/3.601 |
| courtyard | 505.87/491.66 | 192.12/244.48 | 317.30/320.92 | 3.378/3.311 |
| hall | 534.98/526.88 | 225.68/262.87 | 318.13/321.95 | 3.291/3.025 |
| boss1 | 349.43/344.41 | 256.48/316.76 | 453.19/458.95 | 4.153/4.291 |
| boss2 | 385.67/358.39 | 242.97/420.51 | 367.58/385.50 | 4.157/4.478 |
| hall_repeat | 487.55/479.73 | 251.29/297.01 | 318.13/321.95 | 3.400/3.695 |
| boss1_repeat | 343.68/327.22 | 264.09/382.71 | 453.23/462.97 | 4.265/4.611 |
| boss2_repeat | 399.12/360.71 | 234.31/477.86 | 369.82/394.78 | 4.134/4.519 |

## Compact projectile capacity: accepted locally
Common BulletField capacity block64, slack32, shrink gap128 after 30 ticks; cap24000 unchanged. Supply exact current/previous buffers on resize, preserve logical order, alpha/atlas values and visible instance count. No collision/AI/bullet life changes. Fixed-work 8 maps twice exact and historical v1 work reference passes, bytes boss1 15679488->9707520 (-38.1%), boss2 18432000->13854720 (-24.8%). These are generated buffer payload bytes, not GPU bandwidth. Synthetic real renderer 437 checks, seven exact pixels at growth/shrink/expiry/clear/regrowth/phase2, live prefix both buffers exact. Actual authored boss repeat fixed traces matched, actual capacity policy verified and payload reductions required. Initial paired benchmark set flag on old BulletField destroyed at stage setup, so it did not exercise candidate; corrected in prepare_fixture_boss, rejected initial evidence. One manual physics fixture emitted Godot interpolation warning on the initial invalid run; real pixel comparison and corrected trace checks passed.
| Map / pass | FPS ref/candidate | P99 ms ref/candidate | Buffer cycles million ref/candidate | Resizes ref/candidate |
|---|---:|---:|---:|---:|
| boss1/1 | 476.69/463.16 | 3.896/3.887 | 7.451/5.643 | 1/5 |
| boss1/2 | 429.93/464.99 | 4.304/3.764 | 7.515/5.421 | 1/5 |
| boss2/1 | 500.31/500.36 | 3.410/3.378 | 8.215/6.994 | 1/8 |
| boss2/2 | 468.93/474.15 | 3.630/3.601 | 9.045/7.086 | 1/8 |
Buffer producer cycles reduced on all four matched visits, tail improved each, mean FPS mixed (one -2.8%, three nonnegative). More resize calls; total physics and frame results not consistently faster, not a claim of whole-game FPS gain. Conservative local acceptance on fixed-work decrease, exact visuals and no large matched regression. Full 24000 live projectile stress not performed. Diagnostic --legacy-projectile-buffer preserves reference.

## Team ring writes: deferred
Compare only 4 variable float components rather than8 invariant zero/variable components. Lazy writable pointer only on first change. Real pixel checks including movement and death exact; comparisons halved in 8 matched rows. Actual moving samples still needed same writable acquisitions and uploads; 1952 checks, cycles/frame mixed, courtyard P99 +10.3%. Keep default OFF. Existing ring mesh path unchanged.

## Village static broad phase: accepted locally
SceneryCandidateIndex immutable 256px cell grid of expanded prop bounds, query points in input order, original strict y<depth and Rect2.has_point retained, conservative inclusive upper cell registration, visible mask and per-prop output order preserved. No alpha, fade, outline, static run or actor rendering changes. Lazy stage-local index, clear on stage owner change; existing broad phase for unsupported index or diagnostic mode; dense >=96 path unchanged. Reusable for any immutable compatible scenery, currently both civilian maps use same layer. Bounded cell/entry limits. State test9385/9385 includes exact edges, depth equality, duplicates, negative coordinates and immutable returned arrays. Initial test had GDScript Rect2.get_end parse error; fixed to .end and reran. Actual matched viewport tests 10/10 exact full pixels and 24/24 checks; same accepted native actor packet both modes.
| Map | Reference checks | Grid checks | Prop prep ms ref/candidate | FPS ref/candidate | P99 ms ref/candidate |
|---|---:|---:|---:|---:|---:|
| village | 1739880 | 162026 | 0.18581/0.18108 | 485.12/482.93 | 3.352/3.528 |
| entrance | 383040 | 115485 | 0.06978/0.06769 | 702.81/723.57 | 2.603/2.421 |
| village_repeat | 1739880 | 162026 | 0.18589/0.18017 | 484.95/489.42 | 3.524/3.522 |
| entrance_repeat | 383040 | 115485 | 0.07198/0.07089 | 687.52/680.74 | 2.613/2.590 |
Candidate checks decreased 90.7% village, 69.8% entrance. Prop scope improved in all four pairs, total FPS mixed within modest variance and P99 no >10% regression; local default accepted. No claim of dramatic FPS improvement; alpha/outline and node/render cost remain. Old rejected static prop mesh and other candidates remain off.

## Validation before full gate
Native single-job builds pass, default village state9385/9385, campaign662/662, strict route129/129 native owner7/7, fixed-work v1 preflight 8/8 twice with only expected four decreases, unit FX314/314, compact visuals437/437, gate parser9/9, work gate parser10/10. Full rendered gate result appended below.

Native DLL SHA256: 4462e1f9aeed5a51dafe0d86d884a863799ae3f9153c1dfd18243193b40538cb
Evidence: report/engine6_evidence/engine6_rect_batch_work_rejected.json, engine6_rect_render_rejected.json, engine6_compact_buffer_work.json, engine6_compact_buffer_render_matched.json, engine6_compact_buffer_pixels.json, engine6_lazy_ring_rejected.json, engine6_village_index_matched.json. Logs performance_reports/quiet/rect_*, compact_*, lazy_ring_*, scenery_index_*, optimization_final_*.

## Final current default gate
Default work preflight passes with reference unchanged (only four expected reductions in boss capacity rows and bytes). Full actual rendered functional fixture1385/1385, native owner129/129 seven maps, FX314/314, compact437/437. Full performance gate exit1: 19 issues = 4 workload mismatches (boss1,boss2,forest,gate), 7 mean/tail regressions (courtyard mean, entrance mean/P99, Hall mean/P99, village mean/P99), all 8 below800. No frame >16.7ms. Uncapped GL2560x1440 RTX3060Ti. These wall-time samples are not matched A/B; wide regressions include maps without new active candidate work. Cannot attribute them to external load or new code without matched evidence. Preserve previous FPS baseline, no commit/push/export. Accepted local optimizations based on exact fixed-work and targeted matched rendering; release not certified.
| Map | FPS | P99 ms |
|---|---:|---:|
| forest | 475.41 | 3.633 |
| entrance | 588.56 | 3.192 |
| village | 419.04 | 4.648 |
| gate | 580.59 | 3.035 |
| courtyard | 410.44 | 4.317 |
| hall | 414.91 | 4.303 |
| boss1 | 418.03 | 5.024 |
| boss2 | 467.06 | 4.585 |

Next: avoid replacing rect commands with triangles; investigate retained native overlay submission/health-only ordered layers with exact visual and work validation. Profile actual boss projectile grid queries and resize overhead, Hall/courtyard real rendering, village alpha/outline and scene traversal; fixed-work first, matched FPS confirmation. Full 800 target and prior/current global regression isolation remain unresolved.
