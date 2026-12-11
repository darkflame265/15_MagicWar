# Engine 6 transition isolation and final release checkpoint

2026-12-11; base 98199ca. Consolidates the previous uncommitted transition pass and final validation, priorities 24–28.

## Transition isolation (24–25)

Extract _advance_native_entry_deployment and _advance_campaign_transition from Arena. BattalionBattle.advance_campaign_transition uses the shared _advance_army_frame with legacy extensions disabled, guarded against enabled experimental flags. Preserve actual per-role movement, support, boss attacks, collision and resurrection during deployment and settling; not a new native combat implementation. Ordinary Engine6 battle owns the live phase. Lazy creation of BattleWorld, SkeletonRuntime, LegionMovement instead of allocating on every battle. Two unreferenced private broken-line helpers removed; shared fallback logic and diagnostics retained. No gameplay or native DLL changes. Legacy modes and rollback remain explicitly available. No claim of deleting all Engine1–5 code.

Transition A/B 100/100; 305 exact changed-phase tick hashes (50 each forest/entrance/village, 155 boss). Forest/entrance/boss full trace identical in final comparison; Village A post-E gathering differs after tick86, control/control differs after83. Existing 1100us victory route budget causes scheduling variability; final roster/HP/souls match. Normal-HP scripted route seven stages victorious, HP17 at end, boss HP600->300->0, no living allies at victory; 5434 boss ticks, 10 dashes. 33 checks, legacy dispatcher zero, native entry256 ticks, duel deployment94, settle180. Actual human input/subjective presentation not certified. Earlier controlled and rendered victory evidence remains in ENGINE6_BOSS_INPUT_LEGACY_BOUNDARY.md.

Engine3 fixture requested four clerics in a three-slot squad and emitted two pre-existing script errors despite returning zero. Fix test only: split four into 3+1 each team, verify 20+20 bodies, all 40 sprite comparisons pass. No production formation rule change. Final 10 light and 20 additional headless suites pass (including both owner modes), as well as separate full campaign and default route. Light profile hashes/metadata unchanged on prior pass. Existing unrelated art import edits and generated UIDs/translations excluded from commit.

## Final rendered baseline (26)

RTX3060Ti, GL compatibility, editor debug runtime, 2560x1440 uncapped VSync off, single process, two-second warmup each. Durable HP fixtures with actual map geometry and weapons; separate normal-HP route above. This is a final baseline, not controlled proof of speedup from the transition changes. Total 126 requested measured seconds, 69386 frames, 57/57 assertions, zero legacy ticks, zero frames above16.67ms in this sample.

| Map | Seconds | Initial units | Mean FPS | P99 ms | Max ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Forest | 8 | 5 | 559.90 | 3.294 | 4.907 |
| Entrance | 8 | 13 | 656.53 | 2.814 | 4.362 |
| Village A | 8 | 41 | 431.34 | 4.426 | 6.935 |
| Gate | 8 | 50 | 742.95 | 2.457 | 4.100 |
| Courtyard | 12 | 62 | 782.67 | 2.359 | 3.737 |
| Hall | 12 | 77 | 825.03 | 2.160 | 3.142 |
| Boss1 | 20 | 77 | 531.73 | 4.160 | 7.481 |
| Boss2 | 20 | 77 | 524.65 | 4.641 | 11.639 |
| Compact 5000 | 30 | 5000 | 326.77 | 8.426 | 13.292 |

Boss peak bullets814/2037; compact peak1454, 40 forced casualties, E queue completion, no successful revival in dense field. No landing range or collision change. One manual physics-tick MultiMesh interpolation warning during boss2; no production callback failure demonstrated. After final reset nodes308/objects3410, after arena free nodes2. Short fixture does not certify multi-hour memory, physical input, or continuous human play. Prior 180s endurance and memory evidence ENGINE6_ENDURANCE_INPUT_DEPENDENCY.md. Normal game FPS cap remains120.

## Windows release (27)

Use existing Godot4.7.2 release template and unchanged native DLL, separate local build directory, isolated APPDATA. Initial export succeeded but included 976 direct diagnostic/report path entries, PCK1681904308 bytes. Do not distribute that diagnostic export. Add .gdignore to build, report, performance_reports and explicit exclusion filters; Git keeps only marker files under ignored output folders. No runtime references to those folders except report-write destination. Clean export PCK136829188 bytes; reduction91.86%, no excluded directory entries in actual PCK directory table or test screenshot names. No live asset removal. Final directory build/engine6_release_20261211, MagicWar.exe + MagicWar.pck + bullet_simulation.dll + optional console wrapper. DLL hash matches source. Default startup headless180 frames exit0; packaged release debug=false 200-unit courtyard active combat, 428 completed native ticks, legacy0, profile saved, exit0. Headless startup/combat only; full packaged GUI play and clean-machine compatibility unverified. Existing build/MagicWar.exe untouched. Actual performance numbers above are from project runtime, not exported release FPS.

## Final conclusion (28)

Engine6 is default active army simulation across all seven maps. Shared scripts remain intentionally for preparation, civilian behaviors, authored boss patterns, deployment and victory; old experimental paths are isolated and not executed by the tested normal route. No broad legacy deletion or discarded mechanics restored. Core optimization phase can close at this validated checkpoint. Human full campaign, packaged GUI/audio/animation/focus quality, clean-machine test and optional later rollback/diagnostic deletion are acceptance gates, not proven complete.

Evidence: report/engine6_evidence/engine6_final_release.json; logs performance_reports/quiet/transition_reg_*.log, final_all_maps_1440.log, final_clean_export.log, final_clean_startup.log, final_clean_combat.log; images performance_reports/final_release_visual/. Reproduce rendered baseline with run_quiet --allow-gui godot -- --rendering-method gl_compatibility --script res://tests/engine6_tail_profile.gd -- --dev-maps. Export with Windows preset and separate APPDATA containing release template. Do not publish diagnostic PCK or local screenshots.
