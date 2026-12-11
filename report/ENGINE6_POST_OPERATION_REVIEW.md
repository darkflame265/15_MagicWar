# Post-operation code and real performance review
User ended concurrent gameplay (2026-12-12 KST) and explicitly authorized FPS tests. Review b3488ea..6782deb (11 commits), compare latest previous active run c35ee07, without reverting the working tree or touching unrelated changes. GL Compatibility RTX 3060 Ti, 2560x1440, uncapped/VSync off. Serial isolated quiet runners. No game detection, background tasks, package export or native rebuild in this review.

## Initial active rendered check (before corrective policy changes)
| Scenario | Previous FPS | Initial FPS | Previous/current P99 ms |
|---|---:|---:|---:|
| Forest | 588.64 | 666.87 | 3.171/2.658 |
| Entrance | 761.27 | 847.74 | 2.676/2.186 |
| Village | 511.98 | 614.03 | 4.958/3.679 |
| Gate | 859.24 | 850.93 | 2.067/2.000 |
| Courtyard | 826.08 | 853.48 | 2.393/2.104 |
| Hall | 926.50 | 918.42 | 1.950/1.881 |
| Boss1 | 707.09 | 632.67 | 3.046/3.956 |
| Boss2 | 642.73 | 672.56 | 3.910/3.711 |
1385 checks passed; all 8 maps complete; 0 frames >16.67ms in measured windows. Unweighted mean 727.94->757.09 FPS; 3->4 maps meet 800. Historical gate 9 issues including 4 below target, 3 workload mismatch, boss1 mean/P99 regression. Boss peak 1206/967 vs 849/1072; village start checksum differs. No causal claim from historical comparisons.

## Matched full replay
New engine6_post_operation_matched.gd explicitly switches six algorithms together (historical all-on bundle vs all-off; not new final production policy), fixed test RNG/effect clock and deterministic civilian budgets for both modes, same 240 physical ticks with 60 excluded from timing, four display frames per tick (720 measured), four scenarios, independent setup per visit, two reversed-order passes (16 visits, 48 checks). Native checksum, civilian state/path hash, boss full render-buffer hash and sampled shield state exactly equal across each four visits. Not full simulation or pixel proof. Manual frame harness issued MultiMesh interpolation warning once, expected possible fixture limitation; native ordinary active run no such warning. Initial test null-village error corrected before successful runs.
| Scenario | Mean physics ms off/on | Mean separate frame ms off/on |
|---|---:|---:|
| Forest | .29318/.31383 | 1.40672/1.52797 |
| Village | 1.21183/1.18780 | 1.60452/1.51110 |
| Boss1 | 1.21300/1.08647 | 1.63949/1.54692 |
| Boss2 | 1.19365/1.17375 | 1.43745/1.49289 |
Physics separate from render; not real-time FPS. Similar render command counts; render/CPU/GPU timing varies significantly even when trace matches. Full replay does not isolate kernel costs. New headless engine6_post_operation_cpu.gd 46 visits, 138 checks, 240 measured ticks, all per-map traces equal, but whole-tick timings noisy/mixed; do not make isolated acceptance decisions from those alone. All-on vs all-off mean physics +1.26/+1.41/+0.94/+5.03/-2.23% forest/entrance/village/boss1/boss2.
Actual rendered native shield pixels: 24/24 checks, 12 cases, max channel error 0. Forest depth five pixel samples max1.

## Isolated real elapsed-time kernel review
engine6_post_operation_kernels.gd uses authored terrain and 78 bodies from boss2, 55 walls, 1000 seeded synthetic bullets plus 10/tick, 120 native advance ticks per trial, 8 off/on pairs in alternating order; native uncounted advance only timed, spawn and output hashing outside. Exact damage/impact/player-damage/render-buffer hashes across all trials. Route replay: 1338/1574/4087 unique exact native sweep queries captured from forest/entrance/village fixed real map visits; static current geometry, no graph-snapshot argument reproduction, same direct visibility answers. 6 off/on pairs, 12/10/6 corpus passes respectively, scope 2000 end/begin calls per trial. Excludes cache setup. Not actual total frame cost or all possible inputs.
| Feature | Median off | Median on | Change | Faster pairs |
|---|---:|---:|---:|---:|
| Boss wall eligibility (us/advance) | 117.5625 | 29.9792 | -74.50% | 8/8 |
| Touched grid (us/advance) | 32.9583 | 30.3167 | -8.02% | 8/8 |
| Sparse grid (us/advance) | 37.6000 | 31.3667 | -16.58% | 8/8 |
| All three native (us/advance) | 148.2833 | 34.3542 | -76.83% | 8/8 |
| Forest scope reuse (us/scope) | 12.0593 | 2.0605 | -82.91% | 6/6 |
| Entrance scope reuse | 10.3225 | 1.7837 | -82.72% | 6/6 |
| Village scope reuse | 20.3053 | 3.2855 | -83.82% | 6/6 |
| Forest prepared edges (us/query) | 1.4468 | 1.6176 | +11.81% | 1/6 |
| Entrance prepared edges | 1.6399 | 1.8862 | +15.02% | 0/6 |
| Village prepared edges | 3.2140 | 3.3237 | +3.41% | 1/6 |
| Village extended grid | 1.8842 | 3.3757 | +79.16% | 0/6 |
204 checks passed. Decision: retain native three and scope reuse; disable extended-grid and prepared-edge candidates by default in common FormationCover. Fewer GDScript/native counted events did not guarantee lower runtime cost. Prepared metadata now allocated only on explicit opt-in and released on disable; enabling reconstructs current registered edges. No changes to collision rules, native DLL or original small grid. Candidate switches preserved. Production deterministic escape/movement budgets and fair queue stay off. Future default decisions require measured runtime benefit and exact behavior where relevant, not summed counter reductions.

## Measurement correction and post-fix headless verification
Map fixture and old civilian trace read changed route tick once instead of equality with already-advanced native clock. Actual measured 240-tick movement work entrance 1737, village 3070, peak512 each (previously incorrectly 0). New unified reviewed production baseline engine6_post_operation_baseline.json used by map/native/detail gates, older baselines preserved. Projection of corrected movement fields to historical zero used only for explicit migration review; all other high-level counts and native command/visual/state hashes exact. Route detail changes limited to intended geometry policy counters. Gate uses true default terrain switches; --candidate-terrain allows explicit experiment. Diagnostic schedules still on in fixed civilian fixtures. Native collision and render counters unchanged.
New prepared lazy metadata unit 4535/4535, route detail 1244/1244, route budget 1054/1054, civilian trace 22/22, village AI 18 pass lines, normal campaign 96/96, boss contact 123/123. Python map/native/route gates 10/14/12 passed. Unified route gate two runs each 180+242 checks, previous operation gate two runs each 82 checks, zero issues. No new production gameplay timing rule. All counts still workload-specific.

Evidence: report/engine6_evidence/engine6_post_operation_review.json

## Final active rendered validation after correction
| Map | Initial FPS | Final FPS | Final P99 ms | Final peak bullets |
|---|---:|---:|---:|---:|
| forest | 666.87 | 681.25 | 2.582 | 0 |
| entrance | 847.74 | 866.46 | 2.099 | 2 |
| village | 614.03 | 638.68 | 3.408 | 2 |
| gate | 850.93 | 846.91 | 2.078 | 9 |
| courtyard | 853.48 | 886.95 | 1.913 | 16 |
| hall | 918.42 | 911.37 | 2.060 | 13 |
| boss1 | 632.67 | 669.40 | 3.385 | 531 |
| boss2 | 672.56 | 665.68 | 3.409 | 80 |

Final mean 770.84 FPS, 1385/1385 rendered checks, all 8 scenarios completed, four at or above 800, no measured frames >16.67ms. Historical and initial comparisons remain workload-mismatched on village and boss scenarios. Boss2 final peak only 80 vs initial 1072, not a heavy-projectile performance certification. Do not attribute FPS differences to policy changes alone. Target remains unmet.

Historical gate issues: ["boss1: workload mismatch; review or rerun", "boss1: mean_ms regression 5.6%", "boss1: p99_ms regression 11.1%", "boss1: below 800 FPS", "boss2: workload mismatch; review or rerun", "boss2: below 800 FPS", "forest: below 800 FPS", "village: workload mismatch; review or rerun", "village: below 800 FPS"]

Next: rendered boss command/AA geometry retention candidate with dense matched pixel/timing acceptance; village depth/occlusion and forest rendering, then memory/loading and integrated stress. Use operation counts for diagnosis and reproducibility; require measured timing before production acceptance when user permits. Preserve user focus, no game detection. No production DLL rebuild or package export.
