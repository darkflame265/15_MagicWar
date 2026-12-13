# Engine 6 remaining visual parity and matched render experiments
2026-12-12. Applied locally on top of previous uncommitted native owner/entry/FX/knight retirement work. No unrelated changes reverted. All four newly investigated optimization modes remain off by default; existing accepted optimizations untouched.

## Applied visual correctness
- Restore actual player shield protected arc (#83fff2, radius23, .75 alpha) for living allies inside the actual interpolated shield center/radius. Presentation-only input from existing arena shield state; both ordinary and specialist duel paths share the same native renderer. Not a new support aura or a troop ward. No new immunity or other gameplay change.
- Restore actual HP-loss visibility and allied danger outline: fixed .35s burst window, 20% maximum HP accumulated loss or crossing 25% threshold, .65s danger fade. Absorbed contacts do not restart visibility. Native per-unit visual history resets on restore; specialist records net HP loss at its resolved state boundary. Same-tick specialist heal/damage aggregation and exact old overlap are not exhaustively compared.
- Native presentation ABI revision3; old DLL rejected. Retired Iron Will remains removed.

## Verified
- Final native DLL built single job, headless FX92/92, rendered FX246/246 (twice including integrated gate), campaign662/662, common HUD74/74, strict default route129/129 all seven owners, gate parser8/8. 13 rendered fixture captures. Adaptive test: 66 visible units use exact cached poses, smaller culled workload returns to direct computation; pixel equality. Tests include actual damage burst, expiry, absorbed damage, shield inclusion/release, and checksum preservation.
- Earlier exact arc tests143/143, prepared pose rendered234/234. First native build failed because RenderingServer filled rectangle API has no outline overload; corrected to nonoverlapping 1px strips, rebuilt. No source-only completion claim.

## Rejected or deferred candidates
All measurements alternate modes at the same physics snapshot and interpolation fractions; 500 measured frame intervals per mode per row. This is controlled render cost, not gameplay FPS. No visual simplification, no map-name conditional.
- Exact arc geometry cache (128 fixed entries keyed by complete geometry bits): 1840/1880 reuse at Hall, but 721.10->707.98 FPS, presentation .12981->.13043ms. Off.
- Boss tick layer plan: 500 reuse, sync .04777->.02701ms, FPS472.66->466.10, P99 3.742->4.200ms. Full-screen pixel pair failed (5728 differing channels, max3); cannot attribute discrepancy solely to cache without more isolation. Fixture stopped after 7 rows; 1711 checks with failure. Off.
- Prepared unit pose operands (preserve float addition order; per immutable native snapshot, same hit/lean offsets; WARD-dependent pose excluded): actual visual fixture exact at fractions .37/.83, 10 paired rows2440/2440; scope consistently reduced in active rows but frame/P99 mixed. Adaptive policy chooses previous visible count>=64, capped at10000 records; 10 paired rows2443/2443, still inconsistent frame results including boss1 repeats. Threshold is a diagnostic choice, not a gameplay setting. Both modes off. No threshold tuning to hide tail regressions.

| Map | Forced pose reference FPS | Forced candidate FPS | Native present ms ref/cand | Adaptive FPS ref/cand |
|---|---:|---:|---:|---:|
| forest | 750.39 | 772.95 | 0.00804/0.00787 | 790.02/783.17 |
| entrance | 845.53 | 857.06 | 0.01512/0.01374 | 777.53/770.13 |
| village | 550.04 | 529.31 | 0.01537/0.01469 | 498.77/487.43 |
| gate | 725.30 | 727.90 | 0.07937/0.07469 | 740.55/721.46 |
| courtyard | 740.55 | 750.06 | 0.06435/0.05887 | 706.85/690.41 |
| hall | 691.13 | 682.67 | 0.13700/0.13496 | 730.83/747.84 |
| boss1 | 495.73 | 511.64 | 0.05322/0.04535 | 493.86/482.79 |
| boss2 | 524.34 | 530.66 | 0.16558/0.15884 | 429.01/438.92 |
| hall_repeat | 745.50 | 758.19 | 0.12932/0.12527 | 594.57/591.63 |
| boss1_repeat | 473.15 | 480.95 | 0.05911/0.05299 | 460.96/455.48 |

## Current default full rendered samples
2560x1440 GL Compatibility RTX3060Ti, uncapped VSync off. Full rendered1385/1385. Integrated gate fails10 issues: workload mismatch boss1,boss2,gate; courtyard mean+25.2%/P99+57.1%; forest mean+13.7%/P99+40.0%; hall mean+17.1%/P99+24.4%; village mean+5.7%. No historical baseline rewrite. All FPS candidates off. Both CPU and GPU costs rise even in forest where native troop FX are absent in this fixture; no causal attribution to new effects or external load without a matched prior executable comparison. One boss2 frame >16.7ms, none >33ms.
| Map | FPS | Render CPU ms/frame | Render GPU ms/frame | Native present ms/frame | P99 ms |
|---|---:|---:|---:|---:|---:|
| forest | 600.41 | 0.7506 | 0.5593 | 0.0107 | 3.541 |
| entrance | 832.86 | 0.6347 | 0.5157 | 0.0127 | 2.373 |
| village | 643.42 | 0.7508 | 0.5266 | 0.0239 | 3.204 |
| gate | 754.30 | 0.6725 | 0.5338 | 0.0670 | 2.593 |
| courtyard | 505.78 | 0.9727 | 0.6174 | 0.2113 | 4.948 |
| hall | 512.83 | 1.0301 | 0.6008 | 0.2263 | 3.889 |
| boss1 | 477.54 | 0.9769 | 0.6233 | 0.1507 | 6.082 |
| boss2 | 617.51 | 0.7723 | 0.5619 | 0.0954 | 4.066 |

## Next priority
P0: reproduce current regression with fixed workload and prior executable/reference if available; preserve all user local edits. Do not compare different boss bullet workloads as proof of improvement or blame the new visuals without evidence. Full manual visual parity, overlapping layer details and large mass-rise remain open.
P1: prioritize render-server CPU submission/draw calls, boss projectile/render batches, Hall/courtyard native overlay and retained command batching. Avoid repeated tiny trig/cache candidates without measurable whole-frame benefit. Village depth prop preparation .1403ms/frame remains a distinct bottleneck; previously rejected static prop options remain off. No claim of 800 FPS. No commit/push/export while integrated gate fails.

Native DLL SHA256: 35c8ab2ff56050fe93f9332fd8521d802d15e9484e6a5dcc0a9f83b290b45056
Evidence: report/engine6_evidence/engine6_visual_parity_final_profile.json; engine6_visual_arc_boss_rejected.json; engine6_prepared_pose_pair.json; engine6_adaptive_pose_pair.json; visual_parity_captures/. Logs: performance_reports/quiet/visual_*, prepared_pose_*, adaptive_pose_*.
