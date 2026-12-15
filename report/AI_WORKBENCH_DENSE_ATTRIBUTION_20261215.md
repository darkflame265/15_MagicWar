# AI Workbench v1.2: matched active dense workload and local render attribution

Parent a0045a0; production native build a9730fea1973b9e8 and runtime game scripts unchanged. This iteration implements the first, second and fifth steps of the preceding plan, establishes bottleneck targets for the third/fourth steps, and revalidates existing air/info batching in an active matched workload. No new production rendering optimization is accepted; no additional full-gate or live30 run for diagnostic-only changes. No change to previously accepted baselines or targets.

## Dense fixed comparison

Extend the existing bounded GPU scale fixture; reuse its real 1000-unit authored roster, 60Hz physics and active death/revival, shield, lightning and weapon input schedule. 420 fixed ticks per visit, 120 warmup ticks, 300 measured presentations per visit, one explicit interpolation fraction per tick (.25/.75 alternation). ABBA in one bounded rendered process with fresh native roster each visit; not four independent processes. The initial control has four identical trace hashes 26dde644db28c0d8719b50a147b141bf76927c9f7ee3a07ded8331b858876218 and 24/24 checks; final CLI control also passed. Every actual run checks all-visible roster, zero culling, revival, shots, native-only ownership, complete samples and exact start/tick state/event traces. Final CLI validates explicit legacy count, build identity, mode/order and selected input hashes. This is state/workload parity, not a replacement for separate raster parity or live FPS/P99 certification. Separate physics and rendering timings are not additive with offset GPU scopes. Candidate switches explicitly allowlisted.

| Switch | Mean render interval A ms | B ms | Mean change % | P99 A ms | B ms | RS CPU change % | Draw calls A | B | Decision |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| control | 11.695 | 11.452 | -2.07 | 16.029 | 14.558 | -2.18 | 719.49 | 719.48 | within_limits |
| profile_counters | 12.238 | 12.342 | 0.85 | 16.282 | 16.604 | 1.91 | 719.51 | 719.51 | within_limits |
| air_batch | 12.674 | 12.263 | -3.24 | 17.811 | 16.288 | -4.43 | 748.78 | 719.49 | within_limits |
| info_circle | 15.313 | 11.524 | -24.74 | 18.564 | 14.378 | -28.02 | 1098.75 | 719.48 | within_limits |
| profile_sections | 11.556 | 12.728 | 10.15 | 14.350 | 14.969 | -1.07 | 719.49 | 719.48 | regression |

- Existing air-circle/stroke batching remains enabled. Active dense sample reduces measured calls by ~29, mean render interval -3.24%, P99 -8.55%. Existing info-circle batching remains enabled: ~379 fewer draw calls, mean -24.74% observed. Clock, memory clock and power distributions differ, so the entire timing improvement cannot be attributed to the flags. Exact state and call-count differences are stronger evidence. Neither is a newly deployed game optimization.
- Counter-only profiling observed +0.85% mean. Extra present/unit-section profiling with counters enabled in both modes observed +10.15% mean and +4.31% P99 (mean limit exceeded). GPU clocks/memory clock/power distributions differ, including A median memory clock 5001 vs B 810. Preserve this failed diagnostic; not a production regression, and do not claim exact instrumentation overhead. Default profiling remains off during acceptance timing. Control has -2.07% mean, -9.18% P99 and +23.91% GPU mean despite identical flags, showing ordinary timing variability. Separate detailed instrumentation from acceptance timing.
- Final control command elapsed 24.050s. Single-process control and switch diagnostics are fast screening, not a new full acceptance baseline. Do not compare absolute timings with old 4-present/tick authored-stage fixed trace or real 60Hz sample.

## Marginal renderer attribution

Use existing native diagnostic RID inventory and existing HUD/world layer groups. Keep current grouped HUD settings. Add a per-group visible/hidden/visible bracket to the historical frozen attribution path as an opt-in; legacy defaults remain unchanged. Verify simulation checksum and restored call counts. Compare hidden mean with the adjacent visible means, not a distant global baseline. Report local CPU/GPU drift and call reduction separately; CPU effect is marked stable-positive only when the bracket drift is <=10% of local visible mean, the positive effect exceeds drift and calls decrease. This descriptive screening rule is not a new acceptance threshold or statistical proof. Do not rank timings from noisy brackets or add overlapping group deltas. Diagnostic visibility never changes production.

| Stage | Baseline canvas calls | Group | Marginal calls | CPU ms removed | Local CPU drift ms | CPU evidence |
|---|---:|---|---:|---:|---:|---|
| gate | 191 | hud_all | 122 | 0.2420 | 0.0454 | stable_positive |
| gate | 191 | hud_skill | 71 | 0.1956 | 0.1616 | noisy_or_unresolved |
| gate | 191 | hud_info | 30 | 0.0566 | 0.0358 | stable_positive |
| gate | 191 | bodies | 25 | 0.0422 | 0.0072 | stable_positive |
| gate | 191 | info | 11 | 0.0073 | 0.0421 | noisy_or_unresolved |
| gate | 191 | air | 1 | -0.0024 | 0.0166 | noisy_or_unresolved |
| gate | 191 | warnings | 0 | 0.0299 | 0.0860 | noisy_or_unresolved |
| hall | 231 | hud_all | 122 | 0.2545 | 0.1045 | noisy_or_unresolved |
| hall | 231 | hud_skill | 71 | 0.1647 | 0.0249 | stable_positive |
| hall | 231 | bodies | 45 | 0.0916 | 0.0595 | stable_positive |
| hall | 231 | hud_info | 30 | 0.0724 | 0.0189 | stable_positive |
| hall | 231 | info | 29 | 0.0516 | 0.0120 | stable_positive |
| hall | 231 | air | 7 | 0.0691 | 0.1020 | noisy_or_unresolved |
| hall | 231 | warnings | 2 | -0.0173 | 0.0045 | noisy_or_unresolved |
| dense1000 | 617 | info | 214 | 0.4549 | 0.1687 | stable_positive |
| dense1000 | 617 | air | 177 | 0.5560 | 0.0963 | stable_positive |
| dense1000 | 617 | warnings | 30 | 0.3456 | 0.0170 | stable_positive |
| dense1000 | 617 | underlay | 13 | -0.0612 | 0.1217 | noisy_or_unresolved |
| dense1000 | 617 | bodies | 11 | 0.0897 | 0.0874 | stable_positive |

The current frozen gate/hall roster snapshots show 122 marginal HUD calls (71 skill, 30 upper info, 15 resource, 6 motion), and dense1000 shows 214 status info and 177 air calls. These are concrete targets for future exact batching and submission work. Initial unbracketed measurements had substantial visible-baseline drift, especially dense1000 and gate; keep them as superseded diagnostic evidence, not timing conclusions. Current bracketed runs isolate the largest groups more reliably, still without establishing live causal speedup.

## Automation and validation

- New commands: dense-match (control, hud-outer, pose-optimizations, profile, profile-sections, info-circle, air-batch), attribute (gate-hall/gate/hall/dense1000). Both require explicit --rendered. Existing compare-builds/compare-switch include per-mode GPU temperature, graphics/memory clocks, utilization and power min/median/max. Telemetry is descriptive; no automatic clock/power adjustment.
- 19/19 Python Workbench tests pass including incomplete/mismatched dense state, regression, missing telemetry, local bracket restoration/noisy classification and environment summaries.
- Raw logs and JSON paths preserved in engine6_evidence/ai_workbench_dense_v12_20261215.json. Final current control and both existing batch switches have matched traces; profile-sections regression retained. No user editor, saves, tracked runtime, DLL or unrelated work modified.
- Previous production gate 42/42 (83695 checks), live30 8/8 >=500, 6/8 >=650 (gate 637.22, hall 631.91), dense active live 82.12 FPS / P99 19.779ms remain latest production checkpoints. Fixed render P99 below 16.67ms in some comparisons does NOT satisfy live dense target. No new live claim.

## Remaining

Use this faster matched workflow to test new production candidates on gate/hall HUD and dense status/air. Require separate exact raster and affected functional checks before acceptance, preserve failed candidates, then final full gate/live30 only on a meaningful accepted production change. Native source contains a preexisting modified aa_stroke_batch.hpp working-tree status; preserve it. No speculative native rebuild for this diagnostic-only iteration. The full causal FPS decline analysis is still incomplete, all-stage 650 FPS and live dense P99 <=16.67ms remain unmet.
