# Engine 6 DBD A checkpoint: handoff, terminal states and object lifetime

Reference 53a47d3. User is still playing DBD: low-priority serial isolated headless checks only. No GUI, native compilation, performance measurement, memory-size measurement, or large-scale stress.

## Applied

- Ordinary native defeat now uses the existing focus/shield cancellation and cancels pending volley input before recording defeat. The native snapshot remains frozen for the defeat screen; restart still shuts down its owner. Duel resurrection input cannot queue an E command during pause or after death. No damage, cooldown, mana cost, AI or attack timing change.
- Forward-only forest departure no longer retains the entire old ForestPath, BattleStage, BattalionBattle and hidden BulletField. The existing survivor transfer, shared soul economy, player resources and deadline rebasing complete first; then queue-free the forest bullet node and clear the forest reference. R uses the actual campaign location rather than an obsolete forest reference. Forest scenery nodes and shared preloaded art remain available for a new run. Other legacy map caches are not deleted. No claim of a particular memory savings or full leak elimination.
- Extend the light runner with a small handoff/terminal fixture and existing specialist encounter fixture. The handoff fixture verifies a genuine native lethal external contact, frozen defeat, new run, transfer of living/wounded troops, HP/mana/souls, weapon/upgrades, exact relative spell/dash/fire deadlines, shield reset, empty new projectile field, weak-reference release of four forest objects, ordinary R after release. Directly sets boss terminal HP to isolate the victory branch, verifies finalization, soul reward once, no exit, R restoring the entry roster/HP/mana/phase, old boss and host weak-reference release, pause/death E guard, frozen defeat, restart, second victory without paying again. This is a functional fixture, not a normal player playthrough. Existing specialist fixture covers real boss projectile contact, awakening, resurrection and civilian bridge (with artificial durable HP in duel). No new boss rewards, post-victory shop/route, retry cooldown policy, or practice economy rules. The old two-map _run_won and normal Lord duel's separate completion remain a design boundary, not silently reconciled.

## Verification

Initial new fixture had parse issues (non-global duel class and Variant inference); corrected before baseline. Baseline 26 checks, two reproduced failures: native defeat held effects and forest object retention. Fixed 26/26. Expanded final fixture 31/31. Ten final serial suites passed with explicit completion markers and no script/engine errors. Real settings/profile/development preferences hashes and modification times unchanged; distinct per-suite user directories. 352 individual assertions plus aggregate stage-exit suite. No native DLL changes. The two pre-existing art import edits remain untouched. No broad baseline or memory profiling.

| Suite | Checks |
|---|---:|
| engine6_persistence_arsenal_test | 25 |
| game_settings_test | 25 |
| engine6_campaign_input_profile_test | 25 |
| engine6_default_route_test | 96 |
| engine6_handoff_terminal_test | 31 |
| engine6_special_encounters_test | 21 |
| unit_inspection_test | 34 |
| player_dash_direction_test | 67 |
| stage_exit_zone_test | pass (aggregate) |
| development_map_menu_test | 28 |

Remaining: actual normal HP full campaign and boss win/defeat review, animation/audio/UI/desktop focus, actual RAM/VRAM and latency attribution, 5000-scale stress, final legacy dependency removal only after parity. No repeated addition of speculative features. This is the final planned A checkpoint; while DBD continues, only concrete new small functional issues should be addressed. Evidence: engine6_evidence/engine6_dbd_a_handoff_terminal.json, local ignored light_checks/20261210_222834_478716/summary.json and quiet/dbd_a2_*.log.
