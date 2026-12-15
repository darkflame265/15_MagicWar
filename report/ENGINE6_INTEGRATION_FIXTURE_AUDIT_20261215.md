# Engine 6 integration fixture and measurement audit (2026-12-15)

Parent a9d0019. Final native build 98a82acedd8b080a SHA256 e5e2471eeb357c0c644b1192583fe4009fa752b431fcebdb64b0243b36f2782c. Fresh-process load probes passed. Evidence: performance_reports/integration_20261215/. Production gameplay and rendering command generation unchanged; native change is measurement only.

## Functional reconciliation
- Gate formation: c3a51db/dfea7f3 replace obsolete shield lineup with warrior 8, archer 6. Independent exact spawn positions and current courtyard recruitment counts; retain directional shield checks. 70/70.
- Campaign: priority thrust and archer contacts on tick37 (10 vs 1/12 damage), separate actual pursuit dash during thrust cooldown; undead weak skeleton timings retained, human infantry .30 s/3 damage checked; explicitly begin duel through common entry method. 732/732.
- Unit FX: genuine knight dash during spent thrust cooldown instead of assuming dash wins priority. 852/852 headless.
- Fast deployment: current cleric emergency escape can absorb first lethal contact; follow-up same tick exercises handoff without disabling the skill. Every pending unit in each wave is checked for ordered unique membership. 1093/1093; early Hall clear 30 ticks, 54 carried of 67. No changed victory deadline.
- Portal animation: camera follows fixture observer when _process disabled; preserve view culling, label checks and actual opening/dwell logic. 580/580.
- 35 functional suites passed in full_after_deployment before outdated portal fixture. Remaining five passed separately. Added separate command-accounting test 164/164 on final DLL. 41 suites across runs, not one clean full integration run or full final-binary rerun. Gate minima raised for repaired fixtures and new command test registered; no historical assertion silently dropped.

## Fixed work measurement
- Previous line counter counted individual multiline segments while draw_commands counted submissions. Both retained and direct paths now count actual line commands in render_lines, preserving original v1 command meaning. Separate line_segments_submitted and multiline_commands_submitted diagnostics. Actual renderer calls unchanged. 164/164 checks include exact accounting and unchanged segment counts.
- Historical corrected run validates accounting and repeats exactly, but all eight workloads differ from immutable old reference. Not a matched regression comparison. Historical director fixture only selects director policy, not all old balance, roster, deployment or skills. Reference files and strict comparisons untouched.
- Current work initially differed on village input/trace (escape work 33167 vs 4669). Fixed fixture-only recruitment session seed before stage start, same dependency as v5. Current seeded forward/reverse repeated work passes 8/8, zero issues, no historical reference certification. Historical corrected result predates seed fix; not rerun against old reference.
- Full integrated gate remains incomplete (historical comparison blocker; auxiliary and accepted old-reference comparisons not reached). Need versioned current exact work contract and separately preserve legacy evidence, not disguise mismatched workloads as regression success.

## Residual performance
8s detailed rendered samples +2s warmup, RTX3060Ti 2560x1440 uncapped VSync off. Profiling overhead included, not 30s acceptance FPS.
| Scope mean / P99 ms | Gate | Hall |
|---|---:|---:|
| Frame interval | 1.547 / 2.529 | 1.677 / 3.000 |
| Native presentation | .202 / .471 | .319 / .797 |
| Process CPU | .357 / .666 | .485 / 1.004 |
| Physics total | .153 / .307 | .169 / .267 |
| Render server CPU | .720 / 1.192 | .817 / 1.417 |
| Render server GPU | .417 / .927 | .422 / .992 |
Scopes overlap or refer to offset frames; do not sum. Hall slowest frame 3.780 ms, native present 1.043ms nested in process CPU 1.306ms. No new production render optimization selected. Dense active 1000 83.54 FPS, P99 18.684ms, max21.094ms, 419 ticks, all visible, revived. Prior 82.99/17.771/18.587 unmatched. No causal speedup, no min60 claim. All-map 30s not remeasured this turn (last build gate633.7/hall636.6, 6/8 >=650). Next stabilize same-snapshot raster diagnostics and isolate unit submission/RS cost, then actual dense P99 and all-map 650 verification.
