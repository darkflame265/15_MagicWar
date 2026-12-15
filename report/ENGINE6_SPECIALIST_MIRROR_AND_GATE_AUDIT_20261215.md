# Engine 6 specialist mirror and residual gate/hall investigation (2026-12-15)

Parent 3baf4be. Final build b0381468fbfb0f10 SHA256 f91ce83a6dcdf7f56487adf43b1ed0199d5374ac3a3412b6bbf12acc7d5c8b1b, candidate and deployed fresh-process probes passed. Evidence performance_reports/hall_gate_20261215/.

## Accepted
Native specialist mirror packet uses separate PackedInt64Array IDs and 16 double fields (15 existing scalars plus reserved zero), preserves exact row values including infinities, active, previous/facing, HP and support/status clocks. GDScript consumes packet in existing specialist mirror; legacy row path retained for comparison/older DLL. Duel count and nearest eligible live center fused in one ordered scan with same strict comparison. No new simulation or game design changes.
- Duel buffer 2246/2246 including 90 exact reconstructed row comparisons.
- Same snapshot specialist mirror 120 visits per mode per phase, alternating order: phase1 .182033 -> .133583 ms, P99 .297 -> .227; phase2 .169925 -> .126708 ms, P99 .279 -> .258. 1202/1202 checks. Headless initial fixture rejected VSync unavailable (inherited GUI condition); rendered isolated run passed. Max phase2 .518 -> .603 ms, no universal tail claim.
- Final fixed v5 trace 48/48, independent reverse-order compare to immutable v5 reference 0 issues. Final F5 179/179, F5/F10 121/121, scale 19740/19740 and reference 15/15 passed.

## Rejected / unchanged
- Whole active projectile visual packet cache: hall 240 presents, zero hits, mean 1.460 ->1.468 ms; courtyard and boss2 reference/reference controls not stable. Candidate removed and patch archived. This is not a proven actual visual bug.
- Direction reuse / skip mage normalization: hall 1086 hits, 362 builds, 1636 skips, mean 1.423 ->1.398 ms; gate and hall candidate pixel failures, boss reference controls also unstable. No causal attribution; removed all candidate code and archived patch.
- Ward effect disabled in current authored campaign; no obsolete feature optimization or restoration. No accepted new gate/hall presentation or dense info-path change.
- 1000 fully visible active units, production batch selected, 2s warmup +5s sample, 82.99 FPS, P99 17.771, max 18.587ms, 419 ticks, revival true. Prior independent live 82.54/P99 19.101; not matched, no claim of improvement or 60 FPS minimum.

## Integrated and lifecycle
First full local gate stopped after scale/owner because dynamic pursuit marker outdated. Actual fixture ENGINE6_INDIVIDUAL_THREAT 62/62; updated marker and raised minimum from 21 to 62. Duel buffer also added to mandatory gate. Retry passed 5 fixtures: scale, owner, individual threat, practice pressure 41/41, practice parity. Stopped at gate formation (55 checks, 3 failures) requiring old shield roster and old courtyard recruitment. History c3a51db replaced shield infantry with sword infantry; dfea7f3 distinguished warrior role, current authored approach WARRIOR 8/RANGED 6, current practice roster uses authored recruitment. Old test last modified 18e8f74. No production roster changed or old assertions silently rebaselined. Prior binary was not separately run; likely pre-existing based on source/history. Full gate still incomplete, later fixtures not reached. No release certification.
Repeated resource lifecycle: 2 cycles, 22 stage visits, 46/46 checks. Boss texture bytes 366084509 ->579316298 ->366084509 in control, stage resources released. Bounded repeated transitions, not hours-long leak certification. Existing manual-tick MultiMesh warning remains.

## 30-second live
2560x1440 RTX3060Ti GL Compatibility, uncapped, VSync off, 2s warmup +30s per case. 17/17 fixture checks, 8/8 >=500, 6/8 >=650, no legacy. Separate live visits are descriptive; not matched causal comparisons. All sampled maxima below 16.67ms.

| Stage | Mean FPS | P99 ms | Max ms | Peak projectiles |
|---|---:|---:|---:|---:|
| forest | 747.0 | 2.322 | 4.843 | 0 |
| entrance | 944.4 | 2.016 | 3.579 | 2 |
| village | 704.3 | 3.887 | 8.066 | 2 |
| gate | 633.7 | 2.827 | 5.273 | 7 |
| courtyard | 665.0 | 2.714 | 4.633 | 21 |
| hall | 636.6 | 3.001 | 5.136 | 27 |
| boss1 | 663.2 | 4.168 | 12.396 | 661 |
| boss2 | 660.9 | 4.265 | 10.145 | 1491 |

## Remaining
Gate/hall 633.7/636.6 mean FPS below 650. Revisit stable A/A raster controls before new render experiments; focus actual unit/overlay and world/RS submission, not unproductive speculative caches. Repair obsolete gate test against independently confirmed authored current roster/positions (keep historical assertions/evidence and separate shield test), then continue integration and longer stability. Dense 1000 tail still >16.67ms. No thresholds or quality weakened.
