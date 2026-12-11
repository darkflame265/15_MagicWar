# Engine 6 beam, duel transfer, projectile buffers and forest prefix
Base 01bf7ad. 2026-12-11.

## Applied in requested order
1. BeamVisual.draw_boss samples both authored strands in a single loop. Shared axis, center, envelope and palette computations; original sine phases, sample density, AA, vertex/draw order and pulse/streak timing retained. No damage/contact changes. No shader substitution or quality downgrade.
2. IndependentBattleHost.campaign_duel_batch receives ordered state rows and optional escape goals in one boundary call. Existing validated commands are enqueued in original boss/roster/state/escape order; on rejected row roll back newly appended commands. Older DLL and diagnostic serial path retained. Exact 90-tick paired native checksum/roster/events tests pass including rejected batch. Array packing still costs CPU; isolated batch speedup not measured.
3. BulletSimulation.render_buffers computes live rows only and writes exact original neutral tail; GDScript MultiMesh grows geometrically 512/1024/2048/4096/.../24000 instead of immediately allocating 4096 after 512. Current/previous positions, atlas/color/transform, collision simulation and visible count unchanged. The allocation is not a persistent zero-copy buffer; no claim of elimination of all uploads.
4. Active native forest shares world background/shield prefix; original depth-sorted traveler/player/prop/footprint stream stays inline. Pause, inactive native and legacy use original route. Forest player packet intentionally deferred to depth-safe split; do not move player to front/back of all props. All existing eligible maps continue using shared paths.

## Validation
Native Windows DLL build exit 0. Final headless duel/buffer 1907, boss projectile contact 123, campaign 503, common HUD 74, special encounters 21 = 2628 checks; lord mage pattern suite failures 0 (peak 2611 bullets). Rendered 59/59, 8 cases, no sampled legacy AI ticks or >16.67ms frames. First rendered run was capped at 120 using --engine5-playtest: exclude for FPS comparison; functional 59 checks passed. Rerun --dev-maps and explicitly reassert cap/VSync per setup, both 0. No live settings writes; test-user data isolated. No manual full play, visual or audio approval, matched beam pixel comparisons, or new Windows export. Native batch exact paired simulation test is not a live FPS A/B.

## Actual rendered measurements
RTX3060Ti GL Compatibility 2560x1440; 4 seconds measured normal maps, 8 seconds measured duel phases, +2 seconds warmup each, fixed-player durable-HP authored rosters and 60Hz manually stepped physics. Actual attacks and peak bullets differ from prior logs. Not matched historical A/B.
| Map | FPS | P99 ms | Max ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 612.07 | 2.732 | 3.851 | 0 |
| entrance | 852.40 | 2.118 | 3.036 | 2 |
| village | 657.07 | 3.166 | 4.606 | 2 |
| gate | 838.52 | 2.417 | 3.929 | 9 |
| courtyard | 892.29 | 1.902 | 3.029 | 16 |
| hall | 822.10 | 2.275 | 3.290 | 13 |
| boss1 | 715.02 | 3.195 | 5.255 | 1206 |
| boss2 | 699.68 | 3.162 | 4.965 | 680 |

Previous sigil active sample means boss1 637.58/boss2 647.42, previous common world forest 597.69. Current boss1 715.02/boss2 699.68; arithmetic average 707.35, final 800 FPS goal not reached. Fastest courtyard 892.29 vs forest 612.07: gap 280.22. Different workload traces, no attribution of whole FPS change to this patch.

## Remaining priorities (actual normalized scope ranking)
Boss1/2 CPU render server .73796/.72165 ms/display frame, GPU .50070/.51220, process .17053/.15374, physics .10078/.10195, world draw .07958/.08449. These scopes overlap, not additive. Native present .04556/.03037, Lord visual sync .04388/.04524, Lord draw .00946/.03795, duel mirror .02036/.02019, submit .01553/.01842, bullet update .01526/.01240. At target 1.25ms/frame, additional ~.149/.179ms reduction needed. Prioritize render-server submission/GPU and phase2 shield/draw; isolate fixed-state active rays and buffer upload A/B. Then native mirror batching only if measured improvement. Forest world draw .49593, player draw .09018, renderer CPU .68833; split forest actors at exact foot depth to share player packet, then profile prop/traveler draw stream. Village A still 657.07, not near fastest map. Repeat all-map stress/actual play and matched A/B before declaring 800 target met. Preserve attack patterns, AI, art, audio and rollback.
