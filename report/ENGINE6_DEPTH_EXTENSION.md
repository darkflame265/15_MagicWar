# Engine 6 forest depth retention and integrated regression gate
Base c0aa8bd, 2026-12-11.

## Applied and retained
- Forest native world prefix now retains the same shared PlayerPacket used by village/gate/duel. Split the existing ordered party/prop stream at the exact player foot depth; equal depth draws the prop first, matching in_depth_slice. Prefix shield, party, footprints, occlusion/fade and effects order preserved. Only the authored traveler-only roster is eligible; general troops, legacy, debug campaign fixtures and pause use existing fallback. No skipping unit AI or graphics. Existing separate experimental occlusion cache stays disabled.
- Boss vignette writes shader values only on semantic strength/pulse change; audio layer writes volume only on exact mix change. Keep shader formulas, all timing, tracks and animation. No individual speedup isolated for these changes.
- The ground shader crop experiment was rejected: paired 377.21 -> 374.40 FPS, three of four pixel comparisons failed; original production shader restored. The experiment is not default. No claim of boss target improvement.

## Matched forest evidence
180 simulation ticks, alternate control/cached order at identical state and interpolation, 640 measured frames each. Frozen effect clock within each pair, same native checksum and combat clock. 725.64 -> 843.32 FPS (+16.22%), mean 1.37809 -> 1.18579 ms, P99 2.530 -> 2.267 ms. This paired draw-loop benchmark is not normal real-time whole-map FPS. Five full-resolution comparisons at different depth boundaries: max channel error <=1/255 (0-23 differing channels); unchanged player draw counter retained. Test not a manual play/visual approval.

## Final default all-map rendered checkpoint
RTX 3060 Ti, GL Compatibility, actual 2560x1440, cap/VSync zero. Authored rosters, durable HP, manual 60Hz physics, 2s warmup, 4s normal maps / 8s boss phases. Native legacy AI ticks 0 and no frames >16.67ms; 1385/1385 checks across paired, visual, coverage and eight scenarios. These active traces differ from 9cdf3aa, including boss bullets; not historical matched A/B.
| Map | FPS | P99 ms | Peak bullets |
|---|---:|---:|---:|
| forest | 638.65 | 2.849 | 0 |
| entrance | 812.30 | 2.615 | 2 |
| village | 622.48 | 3.679 | 2 |
| gate | 850.61 | 2.031 | 9 |
| courtyard | 816.68 | 2.398 | 16 |
| hall | 870.92 | 2.279 | 13 |
| boss1 | 630.82 | 4.043 | 839 |
| boss2 | 632.70 | 3.946 | 1291 |

## Normalized profiler scope ranking (overlap; do not sum)
- forest: render_server_cpu 0.72859, render_server_gpu 0.54143, forest_depth_split_draw 0.23947, process_cpu 0.09369, world_draw_cpu 0.09168, native_world_prepare 0.03432, physics_total 0.03218, native_world_player_draw 0.01570, engine6_present 0.00792, lord_visual_sync 0.00275 ms/display frame.
- village: render_server_cpu 0.73598, render_server_gpu 0.51463, process_cpu 0.33797, village_depth_prop_prepare 0.13019, physics_total 0.12267, village_depth_actor_prepare 0.11379, world_draw_cpu 0.08809, engine6_present 0.01081, village_depth_prop_draw 0.01044, village_depth_actor_draw 0.00492, lord_visual_sync 0.00258 ms/display frame.
- boss1: render_server_cpu 0.79641, render_server_gpu 0.51556, process_cpu 0.17971, physics_total 0.12238, world_draw_cpu 0.08908, engine6_present 0.05264, lord_visual_sync 0.04367, lord_shield_cpu 0.03586, native_world_prepare 0.02854, duel_mirror_events 0.02461, duel_submit 0.01921, bullet_update 0.01810, native_world_player_draw 0.01382 ms/display frame.
- boss2: render_server_cpu 0.76496, render_server_gpu 0.53641, process_cpu 0.16220, physics_total 0.12531, world_draw_cpu 0.09318, lord_visual_sync 0.04533, lord_shield_cpu 0.03889, engine6_present 0.03250, native_world_prepare 0.02947, duel_mirror_events 0.02473, bullet_update 0.02007, duel_submit 0.01890, native_world_player_draw 0.01294 ms/display frame.

## Extension / automation
- tools/run_engine6_gate.py launches isolated rendered fixture and consumes only evidence from that exact run; rejects missing/failed evidence and passes to existing regression gate. --existing-log can verify a completed isolated run without a second GUI. Fixture checks all Location enum entries except explicitly known debug/campaign launcher entries; ordinary maps require phase 0 and Lord duel both phases. New menu maps missing from case_specs fail. This is not yet CI and is not a general new boss capability registry.
- Command: python tools/run_engine6_gate.py --baseline report/engine6_evidence/engine6_duel_buffer.json [--require-target]. Python checker 5/5 and wrapper 3/3 pass. Existing-log invocation against actual prior baseline returned nonzero with 15 issues (workload mismatches and mean/P99 differences). Do not treat functional pass as performance gate pass.

## Remaining
Both boss phases average 631.76 FPS, below 800. Forest active 638.65, village 622.48; fastest hall 870.92. The new forest result is verified as a render-path gain only. Prioritize repeated matched boss submission / shield effect / native presentation, then village actor/prop preparation, generic stage registration and new role/object/stage extension fixture. No new story map or unit, export, manual visual/audio/play approval, or native DLL build. Unrelated user import/UID changes preserved. Multiple GUI invocations were necessary after shader parity failure and test creation retry; quiet runner isolates user data.

Final headless campaign 503, common HUD 74, projectile contact 123, duel buffer parity 1907, special encounter 21 = 2628 checks, zero failures. Lord mage pattern suite zero failures, peak 2611 bullets. All checks used isolated user data. Python gate/checker 8 tests pass. Rendered functional checks pass, performance gate remains open.
