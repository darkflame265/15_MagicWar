# Engine 6 input route, endurance and dependency checkpoint

2026-12-11; base 890cc59. Priorities 18-20. Game rules, roster, art, map geometry and native DLL unchanged.

## 18. Normal-HP scripted input and entrance diagnosis

Previous bot called movement separately from the production loop. New test-only Arena subclass supplies movement and arcane target/attack request to the ordinary physics loop; production movement/attack reservation/collision/cooldowns/terminal states remain owners. No forced damage, HP modification, direct exit relocation, or early E bypass. Q and blink use normal skill methods; E/R use input dispatch. This is a scripted analog controller, not actual keyboard/mouse/focus or human play. The initial inherited-scene replacement prototype duplicated initialized resources and emitted leaks; replaced by a test-only scene with the same ForestScenery child and one script initialization. Final runs clean.

Last entrance target role8 ID3 at (1121.8,604.6749), HP5, outside solid geometry (nearest footprint ~39px). From the stuck player position (780.1312,292.1526), the test's 24px route clearance pushes the start by (-1.3765,5.5766), finds 23 candidate goals but no path; production 18px clearance leaves start unchanged, 25 goals and path to (862.0172,594.0506). 53/53 reachable candidates at radius45 in fine angular search, 41/41 radius60. Geometry assertion 2/2. Correct bot uses actual clearance and short attack positions; no production geometry or balance change.

Two successful six-stage real-damage traces, no injected kills. Forest HP20 allies5; entrance HP17 allies13 (one legal blink); village HP17 allies41; gate HP17 allies50; courtyard HP17 allies62; hall HP17 allies77. Actual walked exit dispatcher on each. First boss defeat after 2275 ticks, HP204 remaining, allies63; final repeat defeat 2359 ticks, HP300 remaining, allies10. Different trajectories, not deterministic boss parity. Final 19/19 assertions (six walked exits, early E gate checks, native ownership sampled during all seven combats, boss reached, defeat R), zero sampled legacy AI ticks. No manual full victory or subjective focus/audio/animation approval. Do not modify balance based on bot.

## 19. Endurance and memory

Single rendered GL compatibility process, RTX3060Ti, 2560x1440, VSync off, uncapped. Durable performance fixtures, 2s warmup per sample; 180s measured total. 31/31, all four resets release tracked refs, zero legacy ticks. 68,822 frame samples, no frame above 16.67ms. Actual timings:

| Case | Seconds | FPS | P99 ms | Max ms | Physics ticks |
| --- | ---: | ---: | ---: | ---: | ---: |
| Village A | 30 | 411.15 | 4.892 | 7.618 | 1920 |
| Compact 5000 A | 60 | 339.15 | 9.031 | 13.427 | 3719 |
| Boss phase II | 30 | 540.44 | 4.638 | 10.230 | 1920 |
| Compact 5000 B | 60 | 331.87 | 8.249 | 16.209 | 3719 |

Compact A/B identical start and end checksum, tick and event counts, peak bullets1454. This is repeatability, not an optimization comparison. 40 casualties/queue completed, one resurrection event (native event count4); crowded current field still limits safe landings. Render buffer compact A ~33.12MB, B ~33.35MB; reset ~32.21/32.26MB. Static reset 279.75/279.51MB, objects3413/3425 (different preceding maps), arena free nodes2. 34 OS samples in the rendered process: working set604.14-818.27MB; private1123.70-1379.70MB. The watcher began after boot and stopped at process exit; not a matched reset series. Detailed recorder retains a dictionary per frame including phases and sample arrays. Active static memory grew ~0.85MB/s in each compact profiling sample; cannot equate profiled process memory to normal gameplay.

Separate headless no-profiler 5000 cycles (3600 simulated ticks each), 8/8. No detailed arrays. After initial allocations, second cycle tick600 to3600 static618025906 to618032450 B (+6544); reset objects3507/nodes306/resources251 both cycles; reset static531554600 to531565828 B (+11228). No GPU or multi-hour leak certification. Different headless/rendered baseline asset allocations: do not compare absolute memory levels. Actual profiler production change: after successful atomic report publication, clear recorded frame/timing/AI and phase arrays; retain success metadata and keep data on failed report. Nine assertions confirm complete saved JSON and two successful releases. No C++ build required. Rendered benchmark was before this report-only cleanup; no FPS improvement attributed to it.

## 20. Legacy removal dependency gate

Source-based inventory, not exhaustive dynamic call graph. Default F5 route (arena.gd:392) selects Engine6 unless --legacy-campaign. F10 menu options and rollback flag remain; setup rejection currently sets _engine6_failed and explicitly preserves fallback (3054-3072).

| Classification | Evidence / ownership | Decision |
| --- | --- | --- |
| Active native | engine6_campaign.gd -> IndependentBattleHost -> independent_battle_runner/core.hpp; troop_pose_kernel and projectile_contact_kernel included | Keep even if names/comments mention Engine5. |
| Shared active | arena._advance_battle (3439 onward), battle.advance_preparation, victory, deployment, civilian recruitment, authored LordMage advance, _advance_battle_weapons, mirror_specialist/apply_duel_events, BulletSimulation; normal boss projectiles and player collisions | Keep; not obsolete army AI. |
| Legacy fallback/benchmarks | arena._engine6_wants_map / _start_engine6, _engine2_layer in war modes, F10 WAR_MODES, retained_battle_layer.gd, unified_troop_layer.gd, independent_battle_fixture | Separate diagnostic/rollback entry points later; do not delete yet. |
| Constructed bridges | BattalionBattle director (280), LegionMotionBatch (288), director_melee (308), wards (338); native extension registers BulletSimulation plus 12 other classes | Audit construction and shared methods before removing, not blanket deletion. Native combat disables director and director_melee on successful import. |
| Intentionally disabled or retired | Native inspection, old ward/volley/flank/aura/items systems per AGENTS and prior reports | Do not restore. |

All seven active encounters observed native ownership with zero sampled legacy ticks. Shared preparation, peaceful movement, boss solver, render helpers and rollback are still required; safe deletion gate not reached. No legacy code deleted. Next: actual human campaign and boss victory/focus/audio check, isolate shared phase dependencies and rollback/benchmark split, remove only verified unused paths after parity, final baseline. Avoid speculative broad optimization or balance changes.

## Evidence

Final 19 scripted input +2 geometry +31 rendered +8 no-profile +9 profile release checks; 10 light suites passed (live config hashes/mtime unchanged) before report-only cleanup, targeted release test after. Unrelated import modifications preserved. Local logs performance_reports/quiet/input_playthrough_final.log, entrance_geometry_asserted.log, endurance_1440.log, no_profile_memory.log, profile_release.log. Captures performance_reports/endurance_visual/. JSON report/engine6_evidence/engine6_endurance_input_validation.json.

Reproduce: tests/engine6_input_playthrough_test.gd (no overrides); tests/engine6_entrance_geometry_probe.gd -- --dev-maps; tests/engine6_endurance_test.gd -- --dev-maps (rendered, GL); tests/engine6_no_profile_memory_test.gd -- --dev-maps; tests/engine6_profile_release_test.gd. Use run_quiet and isolated storage.
