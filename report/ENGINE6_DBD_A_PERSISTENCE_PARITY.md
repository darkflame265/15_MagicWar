# Engine 6 DBD A checkpoint: persistence, shared inputs and light regression

Reference 51a5b87. DBD concurrent mode. No GUI, performance benchmark, large-scale stress or native compilation. No changes to combat rules, attacks, art, audio or tuning. No retired equipment, relics, auras or specialist behaviors restored.

## 1. Isolated test storage and atomic config replacement

Verified Windows Godot 4.7.2 follows the APPDATA environment set only for its child process. run_quiet redirects project test scripts and low-priority Godot runs to a unique ignored performance_reports/test_user_data/godot_* directory; --isolate-user-data can request it for other Godot runs. Every test has a separate user:// namespace, including default settings.cfg, battle_unlocks.cfg, development_map.cfg and evidence files. Logged ISOLATED_USER_DATA is the actual expected path, verified by the new persistence test. Normal F5/editor play paths remain unchanged. This isolation is verified on Windows, not a guarantee for direct Godot launches bypassing the runner or other OSes. Test output folders are retained locally for inspection, not committed; previous evidence scripts must use the printed path rather than live AppData.

Centralized same-directory config replacement in systems/config_persistence.gd. Settings, battle unlocks and dev-map preferences all write a per-process/time pending file then rename over the previous config; failed writes do not delete the destination and the pending file is cleaned when possible. No file-format migration or fsync/crash-durability guarantee. Wrong types in profile fields and dev-map index now use defaults instead of unsafe casts, negative ownership cannot become an unlock bitmask, reloading a profile with no starting-weapon unlock resets stale selection, successful reload clears old error. Existing valid values, army XP/ranks, ownership bit and save-failure rollback preserved. Test verifies blocked replacement, bad typed fields, roundtrip, purchase rollback, and actual settings hotkey writes inside a fresh sandbox.

## 2. Active gameplay input parity and safe shared code

The prior native combat early return skipped _arsenal_input entirely during ordinary defeat. With the existing G-key arsenal, selecting 1 went to the combat weapon instead, ESC paused, and selection/restart did not persist. New fixture reproduced 6/25 failures before arena patch, then 25/25 passed. Move the already-existing chest and arsenal dispatcher above the owner-specific branch, preserving chest precedence, non-practice restriction, ordinary R, and existing starting-weapon persistence. No new shop access during live combat, new reward source, prices or unlock mechanic. The seven-map Lord duel's existing _run_won still references the older two-map mode, while duel victory sets its own cleared flag and awards boss souls; both pre-existing owners share that design. Do not infer a new gold reward, post-victory shop or campaign-end route without user design approval.

## 3. Dependency / removal inventory (source-based, not exhaustive dynamic call graph)

| Classification | Current source evidence | Decision |
|---|---|---|
| Active default native | arena._engine6_wants_map, _advance_engine6_campaign, engine6_campaign.gd, independent_battle_host/core/runner | Keep: native ordinary army/projectiles, handoff and render ownership. |
| Shared active script and native solver | arena._advance_battle, _advance_engine6_duel_ai, _advance_battle_weapons; engine6_campaign.mirror_specialist/apply_duel_events/finalize_duel; BulletSimulation | Keep: staged deployment, civilian routines, E recruitment, Lord boss phase/attack and boss-aware projectile solver, UI/input and lifecycle. Cannot delete merely because some GDScript looks old. |
| Current rollback and development preview | --legacy-campaign in arena and F10 menu; BattalionBattle/IndividualCombat; campaign_director.gd, campaign_melee_bridge.gd, LegionMotionBatch, skeleton_runtime_bridge; independent_battle_fixture.gd and engine2-5 diagnostic modes | Keep pending parity. Several bridges are explicitly instantiated by BattalionBattle or diagnostic paths; shared geometry and data still used. Need runtime usage verification before splitting. |
| Disabled in current ordinary campaign, still referenced | _configure_campaign_paths sets battle.wards.enabled=false; WardPlanner type/instance, attack observers and tooltip/pose helpers; optional group-fire previews, old group/ward scheduler paths | Do not reactivate. Some shared types and tests still refer to these. Remove only after separate dependency validation, not blanket deletion. |
| Candidate for future removal | KnightDodge class: tracked source search found declaration only, no other named references | No deletion now; confirm dynamic resources, historical diagnostics, tests, and user approval of final legacy cleanup. |
| Retired permanently | old equipment/relic/set/aura rewards and effects, forced volley, knight dodge/extra flank tactics (AGENTS.md and prior approved removal reports) | Do not restore. No new progression or art. |

No C++ or legacy engine files deleted. Safe shared persistence/input consolidation applied instead of destructive cleanup. Full dynamic dependency and real-play parity checks remain.

## 4. Serial automated regression

tools/run_light_checks.py runs a fixed eight-suite functional allowlist, sequentially with below-normal priority, hidden console, per-run timeout, explicit completion markers and error scanning. Refuses an apparent exit-zero without completion marker. Distinct sandbox paths and the content hash plus modification time of all three live config files are checked before and after. Low-priority runner also rejects editor/display/benchmark overrides and multiple build jobs. It is not a general CPU/GPU cap; arbitrary directly supplied scripts are not classified by workload, so use the allowlist for DBD mode. All eight final suites pass. First suite run had one stale dev-menu courtyard assertion: old test called LordGate.advance, which in baseline 51a5b87 only opens a gate, no deployment progression. Corrected fixture to use actual arena physics until common deployment queue drains, stopping before native combat. Production map logic unchanged. No full baseline checkout performed. No unrelated art imports changed.

| Suite | Result |
|---|---:|
| Persistence and arsenal | 25/25 |
| Game settings | 25/25 |
| Campaign input/profile | 25/25 |
| Default F5 route | 96/96 |
| Unit inspection | 34/34 |
| Dash controls | 67/67 |
| Stage exit zone | Pass (aggregate) |
| Development map | 28/28 |

300 counted assertions + standalone exit suite; 8/8 suites; live config hashes and timestamps unchanged. No full manual campaign or performance claim. Evidence: engine6_evidence/engine6_dbd_a_persistence.json, local ignored light_checks/20261210_221543_936258/summary.json and quiet/dbd_a_*.log.

## 5. Next priorities

A follow-up only if DBD continues: targeted small active-function regression (including save failure edge cases and remaining input audit), expand dependency inventory without deleting rollback. B after DBD closes: normal HP complete manual campaign, victory design confirmation as needed, animation/audio/UI/focus review, matched frame-time and 5000-scale tests, then legacy removal after parity, final measurements and reports. This checkpoint intentionally excludes GUI/large stress/benchmarks; no claim of full completion.
