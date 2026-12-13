# Engine 6 common immediate entry and frame-cap power diagnosis
2026-12-12. Local changes applied on top of uncommitted native Hall restoration. No new native build, no owner fallback, no saved preferences or driver changes. Prior unrelated user edits preserved.

## Common native entry
Configure the shared immediate-release policy before stage() for six ordinary campaign maps, including forest startup (no initial reserves). Existing authored and automatically selected portals, class priority, landing collision/terrain checks, one native import and handoff remain. No muster. Boss introduction/duel deployment and dedicated projectile owner unchanged. Legacy and explicitly historical route retain their diagnostic policy.
The first strict default route failed at the gate after forced early victory: intermittent release reset the 3s blockage deadline. Keep 3s continuous-blockage grace; add 8s absolute post-clear bound, never while enemies remain. Unreleased living troops transfer, not discarded. Successful normal release still preferred. This intentionally bounds victory delay; natural battles are not capped.

## Verification
- Strict default route129/129 twice, seven native owners; civilian E/recruitment84/84, native focused309/309, campaign regression656/656. The initial extended regression failed because its support/rise export fixture assumed fully deployed armies; keep that fixture explicitly fully deployed, while default route and actual active map tests verify immediate entry independently.
- F10 active ordinary maps218/218, including actual safe-zone boundary, static terrain-valid mouth per staged role, no forced kills, no duplicate owner, no muster, reserve accounting. Player given durable HP only for fixture. First release on tick14 in five maps with reserves. At3s/6s: entrance5/5, village13/13, gate41/41, courtyard46/50, Hall49/53 (62 total, nine still pending at6s). Max actual mouth offset about60.531px. Forest zero reserves.
- Forced early clear test carries remaining troops: gate14/41 released,27 carried; courtyard14/50,36 carried; Hall15/62,47 carried. Not ordinary balance outcomes.
- Full rendered fixture1385/1385, eight scenarios, 2560x1440 RTX3060Ti GL Compatibility uncapped VSync off. FPS forest671.29 entrance864.70 village685.07 gate850.13 courtyard722.43 Hall649.95 boss1 620.77 boss2 624.67. Different workload prevents matched claims for seven rows; forest P99 +10.2% versus prior native-Hall-after reference. Gate exit1; no baseline rewrite, no release certification. Current all-map 800 target remains unmet. Manual natural-win and Hall full long-duration drain not yet verified.

## Noise diagnosis
Read current saved settings without modification: windowed1600x900, max_fps0 unlimited, vsync=false. Monitor reports144Hz. Device-wide NVIDIA telemetry during four short sequential F5-like starting-scene visits, 2s warmup + 4s sample, five GPU samples per phase. Isolated user data. All VSync off.
| Cap | Actual FPS | GPU board W | GPU temp C | Fan % |
|---|---:|---:|---:|---:|
| unlimited | 690.8 | 59.00 | 45.2 | 0.0 |
| 240 | 240.1 | 23.95 | 43.2 | 0.0 |
| 120 | 120.0 | 21.66 | 43.0 | 0.0 |
| unlimited | 705.1 | 50.56 | 45.0 | 0.0 |

Power draw drops substantially at240/120 with VSync still disabled. GPU fan reported0% throughout; no microphone or acoustic/component localization, so suspected electrical coil whine, not proven; PSU/other fans cannot be excluded. No persistent cap, fan, voltage or power-limit change. Recommend normal play VSync OFF cap144 (or120 if noise persists); 240 optional, uncapped exclusively for explicit performance measurement. No guarantee of silent uncapped operation. User can use existing settings menu; no code changes to cap behavior required.

Evidence: report/engine6_evidence/engine6_common_immediate_entry_rendered.json and engine6_frame_cap_power_probe.json; logs in performance_reports/quiet/common_live_portal_*.log, common_immediate_entry_dev.log, frame_cap_power_probe.log. Diagnostic test scripts retained.
