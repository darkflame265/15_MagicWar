# Engine 6 Hall native restoration and retained portal presentation
Base f155bd7. User explicitly ended DBD gameplay and authorized normal development on 2026-12-12. Local default applied; release gate remains blocked by unmatched historical workload.

## Native ownership
- Single-job quiet SCons release DLL compile/link exit0. Native per-wave pending/acknowledgement/clearance API now present. Hall defaults to native immediate release; no stage-long GDScript combat, no automatic fallback/muster. Historical march explicit flag only; older DLL fails closed. No new C++ solver algorithm or role/balance changes. Existing boss adapter and other stage deployment rules unchanged.
- Actual campaign and F10 Hall: player boundary begins native combat on next physics tick; enemy moves before first allied emergence, released units act while others pending. One native import, zero legacy AI ticks, one export. Forced early victory: 62 original reserves, 16 emerged, 46 preserved for next stage, not natural victory evidence. Development Hall: 49/62 in about 3s, 14 waves, maximum landing distance 60.531px. No parking.
- Removed the obsolete script compatibility work fixture with the production compatibility solver; adapted campaign regression to assert native pending state per unit rather than old muster. Kept prior unrelated user edits untouched.

## Functional and rendered verification
- Native focused292/292 initially; final300/300 including eight camera/culling/opacity key checks. Opt-in real route101/101. Strict default109/109 repeated, native owners7/7, including after portal renderer activation. F10 Hall55/55 repeated. Campaign regression565/565; Python gate6/6. Rendered fixture1385 checks, failed=false, eight scenarios, both before and after retained portal activation.
- Initial F10 test omitted --dev-maps and failed because the menu was absent; corrected command and added explicit test guard. One attempted guard edit had a quoting error and was corrected. Initial campaign regression503 checks/1 failure was obsolete Hall pre-import drain assertion; replaced with stronger new behavior and pending-native checks, rerun565/565.
- Historical integrated performance gate remains nonzero (eight workload mismatches both runs; no valid matched historical comparison). Older baseline missing newer optional workload fields; Hall start state changed intentionally, tick and boss shots/HP may differ. No gate weakening or baseline replacement. No manual natural-win, exhaustive long-duration mouth congestion, preparation/settle FPS, packaging or final 800 FPS certification.

## Root cause and common fix
Before retained portal optimization Hall measured 532.69 FPS. Hall background scope 0.3884ms/display-frame vs courtyard 0.0180; native step 0.0671ms/physics tick (0.0076ms/display-frame). Nested scopes overlap. Portal effect uses battle.clock (physics clock) but background redraw regenerated all rift polys/particles every rendered frame while release pending. New separate common native prefix portal canvas retains exact key [age,opacity,visible portal positions and original indices]. Update only on clock/visibility change; hide when empty, clear on owner lifecycle. Original draw formula/order remains. No reduction of geometry, effect count or time precision; native simulation unchanged. Native eligible forest/village prefixes have no intervening terrain walls; all non-eligible paths keep original drawing.

## Matched portal-only A/B
Two Hall visits at 180 physics ticks, same simulation state/checksum per pair, 990 measured render intervals/mode, alternating order, interpolation retained; all 180 ticks active. 1440 retained frames/180 actual command redraws per visit (87.5% fewer regenerations, not GPU draw calls). Five exact whole-screen pixel pairs (actual/opening/closing/closed/reopen). Courtyard no-rift control. 573 checks, failed=false.
| Scenario | Reference FPS | Retained FPS | Reference P99 ms | Retained P99 ms |
|---|---:|---:|---:|---:|
| hall_0 | 574.16 | 820.94 | 2.863 | 2.087 |
| hall_1 | 552.50 | 773.03 | 3.064 | 2.384 |
| courtyard | 938.19 | 960.51 | 2.286 | 2.135 |

## Fresh full-map active rendered samples (not matched A/B)
RTX 3060 Ti / 2560x1440 / GL Compatibility / VSync off / uncapped. Durable fixture HP, scripted attacks, variable real-time replay. These are two descriptive visits, not causal regressions or human play. All rows native legacy_ai_ticks=0.
| Scenario | Before retained FPS | After retained FPS | After P99 ms |
|---|---:|---:|---:|
| forest | 682.26 | 682.60 | 2.580 |
| entrance | 867.16 | 848.72 | 2.441 |
| village | 659.04 | 643.45 | 3.460 |
| gate | 848.20 | 816.00 | 2.422 |
| courtyard | 839.74 | 853.05 | 2.461 |
| hall | 532.69 | 681.90 | 2.956 |
| boss1 | 688.59 | 632.68 | 3.900 |
| boss2 | 672.13 | 663.45 | 3.241 |

## Remaining priorities
1. Verify natural extended Hall release, post-clear transfer and player-controlled play; inspect remaining common renderer costs by phase. Hall live sample 681.90 FPS, below 800.
2. Current matched workload replay and intentional baseline review for all maps; no automatic migration. Retain exact portal effect and common native owner.
3. Expand common immediate native release to other ordinary maps only after per-map portal geometry, progression, workload and ownership verification; boss remains specialist. No forced global enable in this checkpoint.
4. Keep export/release blocked, no Git commit/push in this checkpoint because integrated historical performance gate still fails; local files and DLL applied.

Evidence: report/engine6_evidence/engine6_hall_native_before.json, engine6_hall_native_paired.json, engine6_hall_native_after.json. Raw quiet logs under performance_reports/quiet/hall_native_*.log and hall_portal_retained.log.
Native DLL SHA256: 3986922878b6e66e329e89eb3054247c47c2bc13488a9ac683046c02686093ec
