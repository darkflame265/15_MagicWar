# Engine 6 performance tracker

## 2026-12-10: Hall frame regression and HUD retention

Baseline source commit 83e141c. User reported earlier Engine 6 hall 800+ FPS and recent 400-500 FPS. The historical exact commit, display settings, camera, combat state and FPS capture are unknown. Searched 465 existing local JSON profile files; hall live logs found for legacy (285.86 FPS) and earlier director (294.78 FPS), but no matching historical Engine 6 hall 800+ recording. These are not substitutes for a controlled historical Engine 6 comparison. Do not attribute the whole historical drop to any particular commit. The immediately prior specialist rollout does not run per-tick civilian/duel mirrors in hall; measured ordinary hall specialist_mirrors=0.

### Reproducible rendered A/B

Run from project root (one graphical process; no C++ rebuild needed):

    python tools/run_quiet.py --allow-gui --timeout 100 --log performance_reports/quiet/hall_render_ab.log godot -- --rendering-method gl_compatibility --script res://tests/engine6_hall_render_profile.gd -- --engine5-playtest

The harness uses actual F10 hall roster/geometry, 77 units, durable 10000 HP fixture, same seed, native engine, two-second warmup and five-second measurement, 60 Hz manually stepped physics, real rendered frames, no scripted player fire, no user interaction. Window 1920x1080, uncapped, VSync disabled, GL Compatibility RTX 3060 Ti/i5-12400F, Godot 4.7.2 debug/editor executable. Detailed profiler overhead applies to both variants. No changes to user's saved settings. Sequence A B B A: A old full-rate HUD redraw; B retained HUD with ~60 Hz update. All four samples retained all 77 units, peak 13 bullets, zero legacy AI ticks and zero specialist mirrors. Final snapshot ticks 480/481, so not exact equal tick counts in each sample. Different from an unassisted normal-HP playthrough. Evidence: engine6_evidence/engine6_hall_render_ab.json.

| Run | FPS (1000/mean frame ms) | Mean frame ms | P99 frame ms | Max frame ms |
|---|---:|---:|---:|---:|
| A1 | 526.64 | 1.899 | 2.944 | 3.463 |
| B1 | 860.83 | 1.162 | 2.498 | 4.246 |
| B2 | 907.43 | 1.102 | 2.217 | 3.416 |
| A2 | 526.47 | 1.899 | 3.013 | 3.987 |

Pooled A: 526.55 FPS, 1.89914 ms/frame. Pooled B: 884.13 FPS, 1.13106 ms/frame. FPS +67.9%, mean frame time -40.4%. P99 improves in both B samples, max does not uniformly improve. P99 reciprocal FPS is not the average slowest 1% FPS. The latter was not calculated. No claim that all maps or active-input play achieve these numbers.

### Actual workload ranking before change

Pool per-phase total milliseconds / number of measured display-frame intervals, not mean per invocation. This correctly amortizes 60 Hz physics and lower-frequency HUD draws across higher-frequency rendering. CPU/GPU/server and nested timings overlap; this is not a sum or percentage breakdown of elapsed frame time.

| Rank | Measured scope | Full rate ms/display frame | Retained HUD ms/display frame |
|---:|---|---:|---:|
| 1 | RenderingServer CPU (includes render submission) | 0.61959 | 0.57685 |
| 2 | Skill HUD CPU draw | 0.52474 | 0.03848 |
| 3 | RenderingServer GPU | 0.50775 | 0.48472 |
| 4 | World draw CPU | 0.21988 | 0.21055 |
| 5 | Campaign HUD CPU draw | 0.06434 | 0.00617 |
| 6 | Arena process CPU (includes native present) | 0.05518 | 0.05125 |
| 7 | Physics total (includes battle AI) | 0.01663 | 0.00981 |
| 8 | Damage-number draw CPU | 0.01335 | 0.01119 |

Nested diagnostic scopes: native present 0.02346 -> 0.02209 ms/display frame (inside process), battle_ai_total 0.00900 -> 0.00540 ms/display frame (inside physics), troop_draw_slice_cpu 0.00785 -> 0.00736 (inside world draw). Native battle AI inclusive mean per tick approximately 0.079 vs 0.080 ms; native runner compute_us/accepted approx 0.034 ms/tick, publish_us/accepted approx 0.006 ms/tick. AI and projectile/contact work not separately timed at finer granularity here; do not claim a standalone projectile rank. Memory usage not measured. Native rendering/AI is not the major measured source in this 77-unit hall case.

HUD draw callbacks in ten measured seconds: 5265 -> 581 (~526.5 -> 58.1 calls/s). Combined HUD draw CPU per display frame 0.58908 -> 0.04465 ms, a reduction of about 92.4%; combined total CPU for the ten-second sampling window also falls ~87%. The skill HUD draws text, seven slots, icons, resources, cooldowns and tooltips each time. It was rebuilding draw commands for mostly unchanged game state every display frame. Retaining the commands between updates removes waste without changing unit behavior, rendering resolution, image quality or physics frequency. The measured A/B isolates redraw frequency, not the earlier exact commit responsible for the user's reported regression.

### Applied

- Retain campaign HUD/skill HUD canvas commands between updates in active native LordGate maps (gate, courtyard, hall). Update at approximately 60 Hz, immediate when viewport size or skill hover slot changes. Boss, precision/bullet-hell, debug/inspection, shop, non-native and special encounter paths remain full-rate. Damage effects and world/native unit rendering stay full-rate. No game rule, attack rate, AI or C++ change.
- Added opt-in per-HUD and damage CPU draw timings and the single-window A/B harness. Full-rate diagnostic override is internal, not a new gameplay setting.
- The rendered A/B used initial raw cursor-change invalidation. After measuring, replaced raw cursor with constant-time exact skill-slot hover hit test shared with BattleSkillBar.draw: movement outside or within one slot no longer forces a redraw; crossing a slot boundary immediately redraws. Tooltip is slot-anchored. Added explicit bullet-hell exclusion. Final refinement validated with 114 boundary assertions and headless campaign tests, not a second rendered run (user prefers one GUI launch per task). No manual input/visual approval. The measured numbers belong to the initial retention variant, not a separately measured final build.
- Initial headless smoke lacked --engine5-playtest, so development menu was nil; fixed invocation, then rendered run completed. Existing test-exit resource warnings persist.

### Verification

HUD cache 114/114; Engine 6 campaign 515/515; default route 42/42; specialist encounters 21/21. One OpenGL A/B run (four phases), no script errors; no C++ rebuild required. No old items/relics/sets/auras or retired AI restored. Existing user import/UID/translation changes excluded.

### Next priority

1. User playtest in normal hall, confirm FPS and HUD responsiveness while moving/firing; performance capture same camera/size and record commit. Compare to exact older Engine 6 commit if identifiable, using isolated checkout, not overwriting working project.
2. Finish remaining visual/audio/UI parity (native grave/rise, attack/hit motion and sound) in coherent batches; rerun hall A/B/normal trace and larger workloads after changes. Never restore retired content.
3. Rendered stress matrix 200/500/1000/2000, then 5000 only if supported safely; compare average and tails, CPU/GPU and per-tick AI. Investigate RenderingServer/world draw next only if actual bottleneck warrants. Use lightweight sampling for final FPS and optional deep instrumentation separately.
4. Resolve resource cleanup warnings and other actual gameplay bugs; full scenario/manual validation; only then remove legacy engine paths. No premature fallback removal.

For future records capture commit/build, map, roster, initial/min units, camera, viewport, renderer, GPU, cap/VSync, scripted inputs, warmup, repeated FPS/frame intervals, tail, normalized CPU phases, GPU timings, native tick counters and memory if available. Keep exact historical comparisons separate from approximate evidence and do not treat nested timings as additive.

## Combat HUD redesign checkpoint

See ENGINE6_COMBAT_HUD_REDESIGN.md and engine6_evidence/engine6_hud_redesign_ab.json. Same-process cached old vs modern A/B: 842.84 -> 803.62 FPS, 1.18647 -> 1.24436 ms; 77 durable hall units, 13 peak bullets, no player fire. One modern sample 789.65 FPS and max 8.885ms. Idle resource layer retained, active effects not separately timed. New HUD has independent resource updates and a static backdrop; no AI change. Continue actual active-input/UI validation before further effects.

## Common HUD and Lord duel checkpoint

See ENGINE6_COMMON_HUD_BOSS_PROFILE.md and engine6_evidence/engine6_boss_hud_ab.json. User-reported 200-400 FPS duel vs 600-700 hall/courtyard. Same-process diagnostic full-rate to common HUD + tick warning sync: phase 1 325.99 -> 496.39 FPS, phase 2 347.65 -> 507.72 FPS. Actual attack counts/HP differ, not exact equal-workload or historical checkout comparison. Skill draw normalized cost ~0.51 -> 0.025ms/frame, precision overlay stays full rate. Final boss label and narrow panel refinements headless only; no hall repeat. Remaining major measured scopes render-server CPU/GPU, world and boss draw; specialist submit/mirror included within AI. All 7 maps common retention; 905 assertions pass.

## Troop presentation and combat feedback checkpoint

See ENGINE6_VISUAL_FEEDBACK_RESTORATION.md and engine6_evidence/engine6_visual_feedback_profile.json. Final current-build rendered hall ordinary 894.81 FPS, active 778.39 FPS (different loads, not old/new A/B); actual native phase captures 1/2/3/4/1 and rings 77/74/74/74/77. Headless active 1000/2000 physics mean .7390/1.5175ms and native present .1648/.3241ms, not GPU FPS. 1009 counted assertions plus audio and damage-number suites pass. Remaining visual quality, audio mix, repeated-map leak diagnosis and rendered stress are next.


## P0 development environment: recurring console focus theft

User decision 2026-12-10: resolve recurring CMD/PowerShell window and input interruption before further repeated rendered testing. See [WebGPT console focus regression plan](WEBGPT_CONSOLE_FOCUS_PLAN.md). Server-side source patched and isolated module checks 21/21 passed; live restart and end-to-end focus/IME verification pending. Do not interrupt active work or change global Windows settings.


## Render lifetime and exact spatial search checkpoint

See ENGINE6_RENDER_LIFETIME_SPATIAL_OPTIMIZATION.md. Reproduced stage-owned resurrection mesh GL errors (8), arena-owned pool 0 including final actual rendered run. Exact spatial queries: strict compact 5000 CPU mean -17.9%, P99 -31.7%; 1320 matching ticks, mass raise 2 cases. Compact 0/40 vs 9x area 40/40; unchanged safety. Final real render 200/500/1000/2000/5000 = 658/560/509/405/243 FPS, boss 432/520, boss max spikes 32/37ms. Separate runs, no uniform FPS gain claim. 1058/1058 checks plus audio/damage and active stress. Further matched rendering/spike profiling, manual visual/audio/UI/normal-play validation, legacy cleanup after parity remain.


## Retained Lord presentation and common reveal cache

See ENGINE6_LORD_RETAINED_PRESENTATION.md and engine6_evidence/engine6_lord_retained_layers.json. Paired same-state fixed-tick boss CPU cost -18.1%/-9.5%, mean diagnostic frame -5.8%/-3.2%; phase1 P99 worsens, phase2 max slightly worsens. Eight spell atlases prepared on boss entry; no cold-load during combat. Common exact contact target reuse preserves fades. 1058 core checks, 32 rendered boss checks and background/isolated pattern/animation/audio/stress checks pass. Normal-play and actual spike/visual/audio/UI verification remain; no legacy deletion.


## Status UI and specialist feedback checkpoint

See ENGINE6_STATUS_SPECIAL_FEEDBACK.md and engine6_evidence/engine6_status_special_feedback.json. Actual UI at four window sizes, paused army idle redraw count 0 vs forced 10/20 frames, living-only preview and exact casualties; contrast warning edges, corrected first-frame native sprite double interpolation, non-restarting weapon cues. Final 1058/1058 core, 184/184 rendered and additional headless checks passed; actual normal-HP six-second hall/duel traces, no legacy ticks. No comparable FPS benchmark or manual audio/full-campaign approval yet. Legacy cleanup still last.


## DBD concurrent gameplay checkpoint

See ENGINE6_DBD_CAMPAIGN_INPUT.md. Shared R, Alt+Tab and F9 modifier handling; real exit dispatcher coverage 96/96; isolated profile checks and related light tests 317/317 plus exit unit suite. Opt-in below-normal hidden runner defaults build jobs to 1; no C++ build, GUI, benchmark or large stress this turn. Known pre-fix settings rewrite and FPS restoration documented. Full real play, visual/audio, matched latency and 5000-scale measurements deferred. Keep legacy fallback until parity.


## DBD A persistence and shared input checkpoint

See ENGINE6_DBD_A_PERSISTENCE_PARITY.md and engine6_evidence/engine6_dbd_a_persistence.json. Per-process Windows test data isolation; atomic config replacement; restored existing native defeat G-key arsenal and starting weapon persistence. Eight serial light suites passed (300 individual assertions plus exit suite); three live config files unchanged in content and timestamp. Legacy/active/disabled dependency inventory recorded; no legacy deletion. No GUI, native build, profiling, or large-scale stress. Manual full route, presentation/audio/focus, matched latency and 5000-scale validation remain deferred.


## DBD A handoff and terminal checkpoint

See ENGINE6_DBD_A_HANDOFF_TERMINAL.md and engine6_evidence/engine6_dbd_a_handoff_terminal.json. Native defeat cancels held effects, duel E guarded, forward forest objects released after survivor transfer. Handoff/retry and one-time boss soul award verified, 31 new checks; 10 serial light suites (352 individual assertions plus exit suite), live configs unchanged. No GUI, benchmark, memory-size sampling, native build or large stress. A planned work finished at this scope; remaining B manual/visual/audio/focus/latency/5000/legacy cleanup deferred.


## B rendered validation and spatial optimization checkpoint

See ENGINE6_B_RENDERED_VALIDATION.md and engine6_evidence/engine6_b_validation.json. Seven normal-HP maps with scripted clears and boss fixtures, 76/76 rendered; 28 headless suites (1506 counted assertions plus aggregate suites); 8/8 C++ parity. Compact 5000 native mean -7.9%, director tick -9.8%; actual separate active 5000 samples 252.3 -> 271.3 FPS, P99 13.256 -> 12.255 ms, max worsened 15.082 -> 18.303 ms. Retired unreferenced knight dodge only removed. Memory point samples recorded. Manual natural campaign/audio/focus and long tail/density validation remain before legacy removal.


## Long-tail terrain and village rendering checkpoint

See ENGINE6_LONG_TAIL_TERRAIN_RENDER.md and engine6_evidence/engine6_long_tail_terrain_render.json. Exact terrain index 8-64 edges: 80,000 contact checks, 2340 matching strict ticks, 11/11 scenarios. 48-edge compact 5000 mean -41.9%, P99 -48.1%. Civilian depth partition and footprint cache 783/783. Rendered 57/57 each; 30s compact 238.0 -> 251.7 FPS, P99 12.944 -> 11.789ms, max 20.675 -> 20.833ms, >16.67ms 4 -> 7. Village world CPU -27.9%, village tail worsens. Separate runs, not exact A/B. Portal invalid Rect2 error fixed 24 -> 0. Older entrance suite failures 6 default/2 legacy reproduced at 8ac10fe. Ten light and 20 additional headless suites pass; manual/audio, recruitment test ownership, worst tails, density and legacy cleanup remain.


## Village A and 512-edge spatial index checkpoint

See ENGINE6_VILLAGE512_OPTIMIZATION.md and engine6_evidence/engine6_village512.json. All current normal maps now supported by native static index; 192,000 contact checks, 15/15 cases, 3420 strict ticks. Village 246.5 -> 265.9 / 286.0 FPS, P99 9.995 -> 6.518 / 6.047ms; different runs. Dominant costs world draw 1.412 and renderer CPU 1.160ms/frame, native step .010ms/frame. Frozen ground A/B/A pixel-identical, ~2.3% FPS benefit. Compact 5000 20s 293 FPS, P99 10.565, max 13.288ms; 48-edge synthetic case modestly regressed. Native recruitment 81/81, legacy fixture corrected (deployment and auto-exit), 59 rendered, 783 partition, 10 light plus 14 headless suites pass. Next: retained depth-safe prop/resident rendering, specialist/director tails, density, manual campaign/audio/focus, then legacy removal.


## Village retained depth / director checkpoint

See ENGINE6_VILLAGE_DEPTH_DIRECTOR.md and engine6_evidence/engine6_village_depth_director.json. Active native civilian depth stream retains props and discrete actor poses, exact alpha/order, fallback on pause/prep/legacy. Village A 286 -> 351.6 / 361.8 FPS (separate runs); final frozen A/B/A 395.7/431.5/381.1 FPS, 4 pixels differ at max 1 channel level; entrance pixel identical; pose/debug 14 pixels after FPS mask. Route graphs warmed one per preparation tick; route interval prototype rejected as slower. Filtered director candidates 15 cases/3420 strict ticks/192000 contacts, compact5000 3.102 -> 2.874ms mean, P99 10.917 -> 8.964ms; raw cache rejected. Rendered 30s compact 293.9 -> 302.8 FPS, P99 10.617 -> 9.911ms, max 16.869 -> 15.791ms; equal start/end checksums and event counts. 5937 depth state checks, 32/35 rendered, 10+15 suites pass. Remaining: route tails, renderer/native present cost, deployment density, full manual campaign/audio/focus then legacy cleanup.


## Deployment density / route deadline / render reuse checkpoint

See ENGINE6_DENSITY_ROUTE_RENDER_REUSE.md and engine6_evidence/engine6_density_reuse.json. 150 stationary deployment one portal 42->51, three 126->150, 1126 safety checks. Compact 5000 disk area 4.4758x field; E range unchanged, dense 0/40 vs spacious 40/40 parity. 192000 contacts, 15 scenarios, 3420 strict ticks. Route guard 131 checks, isolated max excess 56-66 -> 30-47us, total cost increases and live P99 4.381ms. Final props/attribute A/B/B/A all four pixel-identical; native present ~2.3% isolated CPU gain; distinct active runs Village 361.8->440.6 and compact 302.8->342.1 FPS, compact max 12.719ms, no >16.67ms in final 30s. Rendered 34/38 checks, 10+17 headless suites pass. Preparation retention, route tails, buffer/memory review, density for future authored maps, actual full campaign/audio/focus and legacy cleanup remain.

## Playthrough / repeated memory / native footprint sweep checkpoint

See ENGINE6_PLAYTHROUGH_MEMORY_QA.md and engine6_evidence/engine6_playthrough_memory.json. Controlled seven-map route 118/118 rendered, 19 captures. Exploratory 5/7 bot bypassed early E gate; corrected native/control/GUI bot stops entrance at one enemy HP18, separate boss defeat/restart passes. Eleven resets release old refs; 5000 per-run reset counts stable, no long-run leak certification. Exact footprint sweep 36857/36857, 40 blocked routes mean -11.1%, max not consistently improved. 10+17 headless suites pass, build successful. Human route, subjective audio/focus, matched long-run tails and legacy cleanup remain.
## Input route / endurance / legacy dependency checkpoint

See ENGINE6_ENDURANCE_INPUT_DEPENDENCY.md and engine6_evidence/engine6_endurance_input_validation.json. Actual 18px vs test24px clearance reproduced entrance stall; no gameplay fix needed. Test-only input adapter clears six stages twice, walks exits, HP17 at boss, loses (boss HP204/300). Final 19/19, zero sampled legacy ticks. 1440p uncapped 180s four samples, 31/31, 68822 frames, no >16.67ms; compact repeats 339.15/331.87 FPS, identical checksums/events/ticks. No-profile headless 2x3600 ticks stable reset counts, 8/8. Profiler releases histories after successful save, 9/9. Ten light suites passed. Shared active and rollback dependencies inventoried; no legacy deletion pending actual full play/focus and parity.
## Full input victory / legacy boundary checkpoint

See ENGINE6_BOSS_INPUT_LEGACY_BOUNDARY.md and engine6_evidence/engine6_boss_input_cleanup.json. First headless and final rendered actual-damage scripted controller clear seven maps, boss HP600->300->0, player HP15/4; no HP/damage override or exit relocation, 20/33 checks; final +50 souls once, 9 captures, zero script army ticks while native host active. Rendered manual tick interpolation warning noted. Catalog 95 modes/12 plans separated, 124 golden checks. Shared preparation and script army tick wrappers, F5/rollback 7+7 smoke tests. Unused lord_grimoire_effects script/UID deleted only; no engine/rollback deletion. 10 light +17 additional suites pass; human quality check, shared peaceful/deployment isolation, final legacy decision and matched performance remain.
## Transition isolation / final Windows release

See ENGINE6_FINAL_RELEASE.md and engine6_evidence/engine6_final_release.json. Shared transition 100/100; 305 exact changed-phase ticks; post-E timed routes vary in control/control. Full normal-HP scripted victory HP17, 33/33, legacy dispatcher0, entry256/duel94/settle180 ticks. Engine3 fixture repaired (3+1 clerics), 10 light +20 extra suites pass. 1440p uncapped final nine samples 57/57, 69386 frames/126s, no >16.67ms, 5000 FPS326.77; no controlled speedup claim. Clean export excludes local diagnostic outputs, PCK1681904308->136829188 B, headless startup and 200 native combat428 ticks/legacy0 pass. Existing DLL unchanged. Manual and packaged GUI acceptance remain, old diagnostics/rollback retained.
## Shared scenery and retired sentry checkpoint

See ENGINE6_SHARED_SCENERY_RETIREMENT.md and engine6_evidence/engine6_shared_scenery.json. Role5 retired/rejected, entrance archers unchanged. Common exact occlusion 4692/4692; static nodes Village A30->18, entrance19->5, draws unchanged, frozen pixel identical. 94/94 rendered checks; active village382.13->381.31 FPS, process CPU0.500->0.474ms; no overall speedup claim. All nine optimized active fixtures no >16.67ms or legacy ticks. 10 light+27 additional runs pass, full scripted victory, clean export629 entries and 200 combat429 ticks. True render batching, remaining AI and prep/settle work pending.

## Village A resident rendering improvement

See ENGINE6_RESIDENT_RENDER_OPTIMIZATION.md and engine6_evidence/engine6_resident_render.json. Active Village A control438.01->542.76 FPS (+23.9%) final repeated samples, frozen337->281 calls; actor prep0.131->0.084ms, renderer CPU1.030->0.762. Shared 48MiB original-body/raster-ring atlas, build60ms at entry; ring edges not pixel identical, cache-only exact. Final 95/95, 10 light +12 extra suites, normal-HP boss loss then repeat victory HP9. Clean release startup and200 combat pass; no DLL change. Props and preparation/settle next; 600FPS not yet achieved.

## Village A scenery render checkpoint

See ENGINE6_PROP_RENDER_OPTIMIZATION.md and engine6_evidence/engine6_prop_render_20261211.json. Descriptor prep .202->.161ms (-20.2%), active A/B mean 526.34->541.59 FPS. Static atlas Village active 540.81->564.93 FPS, frozen calls281->273, max RGB channel difference1. Atlas only default in Village A, entrance trial slower. Final default Village549.17 FPS, 8 samples/59 checks, 13552 headless checks and 72 A/B rendered checks pass. 600 FPS remains unmet; no new export. Remaining dynamic batching, preparation/settle and specialist/player/background profiling.


## Village player and ground packet checkpoint

See ENGINE6_VILLAGE_PACKET_OPTIMIZATION.md and engine6_evidence/engine6_village_packets.json. Frozen Village615.49->694.93, active controls554.51->combined570.76 FPS, best598.26. Player draw .0982->.0127ms/display frame; entrance738.44->824.95. Exact phase ground prototype pixel identical but settle slower; default disabled. 8077 depth, 62+108 rendered, 77 phase, 81 recruitment, 503 campaign, 104 visual and life/workstation suites pass. No AI change, no new export. Active600 remains unmet.


## Village candidate batch and target checkpoint

See ENGINE6_CANDIDATE_BATCH_OPTIMIZATION.md and engine6_evidence/engine6_candidate_batch.json. Native broad-phase batch, exact target reuse and outline packet caching: final controls603.41->618.22 FPS, prop prep .162825->.128369 ms (-21.2%), entrance819.63->826.27. Default 12s Village samples600.81/604.65 (mean602.73), all seven maps/8 phase scenarios passed, 15614 assertions. Windows build engine6_batch_20261211; DLL hash and isolated startup smoke verified. No human play/visual/audio acceptance or full boss victory. Further AI, signature and prep/settle work deferred; preserve default quality.


## Boss overlay checkpoint

See ENGINE6_BOSS_OVERLAY_OPTIMIZATION.md and engine6_evidence/engine6_boss_overlay.json. Active phase1 514.42->580.17 FPS; phase2 522.27->562.16, differing workloads. Final matched trace mean frame time -6.1%/-6.4%, 9662 assertions pass. Shield base, marker, precision HUD and awakening uniform retention. Shared player shield integration and world player packet remain next; 650 FPS goal not met; no new export.


## Common world packet checkpoint

See ENGINE6_COMMON_WORLD_PACKETS.md. Boss AB 601.28/646.37 FPS; final8s 659.02/614.09; gate862.26 courtyard862.76 hall901.01 village635.67 entrance858.07. Fixed gate opacity comparison max channel1. Forest unchanged. No new export.


## Retained sigil and cross topology checkpoint

See ENGINE6_SIGIL_OPTIMIZATION.md. Active phase1 619.38->637.58 FPS; phase2 660.58->647.42 (different workloads). Matched mean frame time -0.2%/-2.9%; 6 fixed image pairs pixel identical; 918 assertions pass. No new export. Next isolate beam and native duel data transfer; forest integration remains.


## Beam / duel batch / projectile buffer / forest prefix checkpoint
See ENGINE6_DUEL_BUFFER_OPTIMIZATION.md and engine6_evidence/engine6_duel_buffer.json. New DLL built; 2628 headless checks plus Lord Mage pattern suite, 59 rendered checks pass. 1440p uncapped forest612.07 entrance852.40 village657.07 gate838.52 courtyard892.29 hall822.10 boss1 715.02 boss2 699.68; no >16.67ms frames or sampled legacy AI ticks. Different traces, no controlled speedup claim. Initial 120 FPS capped run excluded. Forest shared shield/background active, depth-sensitive player packet still inline. 800 goal unmet; renderer CPU/GPU and phase2 shield/draw, then forest depth-safe actor packets next. No new export or manual visual/audio acceptance.


## Content scalability and regression gate checkpoint
See ENGINE6_SCALABILITY_GATE.md and engine6_evidence/engine6_scalable.json. AGENTS.md data-first registration and explicit performance acceptance rules; gate script and 5 tests. Two all-map trial runs 543 checks each, 4 fixed-state checks, 503 final campaign checks. Forest fixed 770.47->779.86 FPS but active benefit unverified; diagnostic disabled. Aura fixed 533.17->532.39, four pixel-identical pairs; production shader restored. Active measurements regress across unchanged maps, 18 gate issues, not a matched workload; investigate stable repeated active baseline. No final default rendered rerun or new export. 800 goal remains unmet.


## Forest retained player and extension gate checkpoint
See ENGINE6_DEPTH_EXTENSION.md and engine6_evidence/engine6_depth_extension.json. Forest shared player depth split enabled for traveler-only native forest (matched 725.64->843.32 FPS, five pixel comparisons max 1/255). Vignette/audio unchanged-value submission suppressed. Ground crop rejected after failed pixel and neutral/slower A/B; original shader restored. Final active 8 scenarios, 1385 checks, no >16.67ms or legacy AI ticks. Boss1/2 630.82/632.70, forest 638.65, village 622.48; 800 target and performance gate remain unmet (15 issues, unmatched historical workload). Integrated gate runner and menu scenario coverage; no new content stress fixture or manual approval.


## Storage and runtime checkpoint
See ENGINE6_STORAGE_OPTIMIZATION_PLAN.md and engine6_evidence/engine6_storage_audit.json. Project 8.274->2.706 GiB, reversible external archive 4.660 GiB, regenerable cache removal 1.035 GiB. Clean PCK 136829188->134426636 bytes, zero excluded entries. Village visibility-mask reuse paired 696.96->706.90 FPS, exact state 9324 checks; sampled view all props visible. Boss low-roster batching rejected (both slower). 800 target remains open, no final all-map run. Historical raw isolated reports now in archive.


## Stage-owned resource checkpoint
See ENGINE6_RESOURCE_LIFECYCLE.md and engine6_evidence/engine6_resource_lifecycle.json. Seven village assets no longer pinned in unrelated stages; measured boss texture memory 75.33 MiB lower, repeated release verified. Export 119842080 bytes, startup smoke pass with current DLL. Per-field boss uniform experiment rejected. Final active all-map 74 checks, boss1/2 616.16/647.56 FPS; six historical gate issues, 800 remains unmet.


## Concurrent gameplay checkpoint
See ENGINE6_GAMEPLAY_MODE_CHECKPOINT.md. Extended stage ownership to entrance and LordGate approach/courtyard/hall; 81 checks and direct background obstacles 26 passes via serial below-normal headless runner. No FPS/VRAM or export run; prior bottleneck ranking retained. Static asset inventory 169 assets, 16 unmatched candidates, no deletion. Gameplay mode persists until explicit user end.


## Concurrent gameplay render preparation
See ENGINE6_GAMEPLAY_RENDER_PREPARATION.md. Shared forest traveler draw helper, optional one-pass stable depth buckets (disabled by default), exact dispatch test 182/182, forest rendered A/B and extended 480-tick boss overlay matched fixture prepared and parse-checked. No rendered runs, no new FPS or memory measurement, no native build. Gameplay mode remains active.


## Concurrent gameplay shared shield checkpoint
See ENGINE6_GAMEPLAY_SHIELD_PREPARATION.md. Shared shield tint/angle reuse active, optional cached ripple-local geometry and one transform per ripple (disabled until rendered acceptance). 6243 geometry checks plus 13 shield area checks pass; matched probe parse-only. No new FPS or GPU measurements; gameplay mode remains active.


## Concurrent gameplay village preparation
See ENGINE6_GAMEPLAY_VILLAGE_PREPARATION.md. Common exact ordered candidate batch cache (disabled until acceptance); retained NPC draw entry wrapper and melee pose reuse active. Corrected packed-array aliasing; final 284/284 direct checks pass, matched probe parse-only. No new performance or memory numbers. Gameplay mode remains active.


## Concurrent gameplay dependency checkpoint
See ENGINE6_GAMEPLAY_DEPENDENCY_CLEANUP.md. Legacy catalog 124/124 and project-context forest fixture 182/182; graph 469 resources, no static export conflicts. No rendered measurement, export or compile; gameplay mode remains active.


## Concurrent gameplay legacy options extraction
See ENGINE6_GAMEPLAY_LEGACY_OPTIONS.md. Diagnostic option selection moved into standalone Plan module with original before/after renderer attachment phases; 103 modes, 52 fields, 5460/5460 golden checks; project-context load 182/182. No rendered/route measurements. Gameplay mode remains active.


## Post-game validation checkpoint
Post-game normal mode: see ENGINE6_POST_GAME_VALIDATION.md. Forest stable buckets accepted; shield transform and village exact cache rejected for default. Six shared prop resources unpinned; 31-path lifecycle passes. Latest normal all-map average 705.77 FPS, target 1/8, gate not passed; focused gate/yard/hall repeat all >800. Route and package smoke pass. Preserve both evidence sets.


## Native shield command checkpoint
See ENGINE6_NATIVE_SHIELD_COMMANDS.md. Ordered native shield ripple submission accepted and enabled (4/4 mean gains, 16 exact pixel comparisons), rebuilt DLL. Active all-map 82/82 functional, mean 727.94 FPS and target 3/8; gate 13 issues. Negative-control village/entrance flag switch negligible without impacts; long-session variability remains unresolved. No new package.


Fixed-trace and atlas checkpoint: see ENGINE6_FIXED_TRACE_AND_ATLAS.md. Independent boss RNG seeded for diagnostic only, NVML samples 0.25s, seven maps match four visits, village remains nonmatching. Final 14/16 pairs, no target certification. Resident atlas releases on noncivilian entry/reset; 64 MiB same-state monitor delta, 11/11 actual ownership checks. Continue deterministic route work and real render command retention.


## Operation-first checkpoint
See ENGINE6_OPERATION_PROFILER.md. User chose counts over game detection or routine FPS. Optional GDScript ledger and existing native stats; 5 scenario/variant rows, exact two-process baseline gate passes, 9 Python tests and existing 10009 functional checks pass. Forest existing bucket 1680 -> 240 point evaluations; warm blocked routes clear_travel 70 -> 65 (warmup excluded). No new FPS or rendered validation; next deterministic budget route and per-map/command counters.


## Deterministic route work checkpoint
See ENGINE6_ROUTE_OPERATION_BUDGET.md. Shared optional escape/movement allowances, exact resumed paths and counters; 1054/1054 route/standalone checks, native civilian 22/22 twice across processes, existing operation baseline unchanged, default route 96/96 and village AI 18 passes. Candidate flags off in production; no FPS claim or full determinism proof. Next headless command counts and whole-map operation baseline.


## Headless command profiler checkpoint
See ENGINE6_RENDER_COMMAND_PROFILER.md. Script reference impact command sink and shared packet redraw request counters, 13 rows, 3329 checks per run, exact baseline/repeat gate. Dense transforms 72 -> 24 but unchanged primitives; shared transform stays disabled, native enabled and not instrumented. No GPU draws/FPS measured. Next whole-map deterministic operation baselines and deeper native/script counters.


## Authored-map operation baseline checkpoint
See ENGINE6_MAP_OPERATION_BASELINE.md. Eight scenarios, 40 counters, 240 native ticks after deployment/warmup; four independent forward/reverse runs each 180/180, exact row equality, canonical gate zero issues/changes. Previous operation and command gates unchanged. No production behavior or FPS claim. Next native/boss projectile and render-command counters, village total route-work reduction.


## Native operation profiler checkpoint
See ENGINE6_NATIVE_OPERATION_PROFILER.md. Shared native emitter/trace sink, 21 opt-in collision counters. Native gate exact repeat and old map parity, 180+242 checks per run; standalone 97/97. Boss1/2 wall candidates 4621430/6565185 vs 44/16 segment tests; grid clears 1152000 each. Next ordered wall eligibility and touched-cell grid optimization. Native rebuild single job, no rendered tests or FPS claims.


## Ordered wall eligibility checkpoint
See ENGINE6_WALL_FILTER_OPTIMIZATION.md. Default enabled; boss1/2 candidate+classification visits 4621430 -> 136620, 6565185 -> 140580 (97.04/97.86% fewer). Additional list costs recorded. Exact old map/native non-wall/visual outputs, 238 new unit checks, native repeat gate zero issues and historical baseline preserved. Next touched-cell grid clears. No FPS measured.


## Touched grid checkpoint
See ENGINE6_TOUCHED_GRID_OPTIMIZATION.md. Default enabled; boss1/2 clears 1152000 -> 8120/9538, checks 18960 each, records 8111/9524. All other sampled state and counters match, 606 new unit checks, native canonical repeat gate zero issues. Next sparse ordered cell traversal. No FPS claim.


## Sparse grid checkpoint
See ENGINE6_SPARSE_GRID_OPTIMIZATION.md. Default enabled; boss1/2 cell visits 722956 -> 20372, 1032906 -> 47733; including mask resets/writes/row queries 294159/427528 counted events. Exact old state and unrelated counters, 488 unit checks and canonical gate pass. Next village route total-work profiling and reduction. No FPS measured.


## Route detail checkpoint
See ENGINE6_ROUTE_DETAIL_OPTIMIZATION.md. Village bounds visits 69051 -> 19354, grid bookkeeping separately recorded; scope rebuilds 240 -> 0 with exact array membership comparison. Default conservative extended sweep and scope reuse; deterministic budget remains off. 1244 checks, exact detail/map/native gate. Next remaining narrowphase/static link work and budget fairness. No FPS measured.


## Prepared footprint edges checkpoint
See ENGINE6_PREPARED_EDGES_OPTIMIZATION.md. Default on; 36384 runtime edge length calculations replaced with cached geometry in 240-tick fixtures. Exact repeat rate <=4.38%, no additional result cache. 4531 new checks, old counters/state exact, canonical detail gate passes. Next deterministic NPC scheduling fairness and active movement coverage. No FPS measured.


## Route scheduling calibration checkpoint
See ENGINE6_ROUTE_FAIRNESS_CALIBRATION.md. 256/512/1024 slots compared, 512 fixture recommendation. Optional FIFO improves first-service fairness at low budgets but delays early completion and adds repeated checks. Actual native controlled movement 3/3 paths/progress, 8488 slots both policies, first path ticks 4/10/16 vs 10/15/16. 344 and 26 checks per process, exact independent repeats. All production flags remain off; existing gates unchanged. Next boss retained geometry/commands.


## Post-operation real performance review
See ENGINE6_POST_OPERATION_REVIEW.md. Initial active mean 757.09 FPS, final 770.84; workload mismatches limit historical comparisons. Matched replay exact sampled traces, shield pixels max0. Isolated native wall/touched/sparse all faster, scope reuse faster; extended grid and prepared edges slower, default off and lazy metadata only when requested. Corrected movement work entrance 1737/village 3070. Unified detail/map/native baseline, gates unchanged except reviewed counters. Final active 1385 checks, 4/8 >=800, no >16.67ms. Boss2 light workload not target certification. Next retained boss geometry.


## Retained shield mesh checkpoint
See ENGINE6_SHIELD_MESH_OPTIMIZATION.md. Accepted shared fill/rim: matched FPS +42.7..48.6% phase1/+28.8..29.9% phase2, shield CPU -71.8..72.3%/-59%, draw calls lower, pixels exact. 721 command checks, final27 pixel checks. Ordinary mean759.24,4/8 >=800; boss workload mismatch, gate/yard repeat recovered, village timing open. Next village NPC/prop rendering.


## Village preparation review
See ENGINE6_VILLAGE_PREPARE_REVIEW.md. Three candidates verified visually/functionally but not accepted for production. Native static occlusion targeted scope faster, overall FPS inconsistent and entrance P99 regressions >10% twice. Layout and compact pose no reliable improvement. Final mean 782.23,4/8 >=800; exact route/render gates pass. Next retained native actor packet traversal and larger rendering costs, not more tiny key variants.


## Native civilian actor packet checkpoint
See ENGINE6_VILLAGE_ACTOR_PACKET.md. Three matched village trials +4.6..7.3% FPS, actor preparation incl snapshot -48.4..49.9%; entrance +0.2..3.4%, scope -24.7..27.3%. Default enabled, final28 exact pixel cases,11122 unit and9326 depth checks. Exact route/render gates unchanged. Ordinary full map mean706.03,2/8 >=800, noncivilian repeat gate818.59/yard826.34/hall913.34. Global regression not ruled out; matched win established. Next static prop/background rendering.


## Static prop rendering review
See ENGINE6_STATIC_PROP_REVIEW.md. Three candidates tested twice; settled target scope faster but village FPS slightly lower, empty background village FPS +1.7/+3.0% but entrance first P99 +21.4%, atlas mesh unchanged draw calls and max1 pixel difference. All default OFF. Exact depth/route/render gates pass. Next forest rendering, then resources/transitions. No new ordinary all-map FPS measurement.


## Revised active roadmap / DBD offline checkpoint
See ENGINE6_ACTIVE_ROADMAP.md (supersedes historical pending lists). User reactivated DBD mode. Offline audit: 7/8 scenarios four matching sampled traces, village three groups; same-trace forest 548.46..729.15 and entrance548.90..854.32 FPS historical. Cause unknown; no new live measurements. Latest historical all-map renderer CPU largest listed scope. Gate now separates mismatching workloads from measured regression while retaining failure and 800 target. Python offline10/10 and gate8/8. No new engine/runtime change. Next common render/presentation duplicate-work inspection only, controlled replay after explicit release. Already delivered ownership/storage/transition/modularization not automatic repeated priorities.


## Portal arrival / preparation phase checkpoint
See ENGINE6_PORTAL_ENTRY_PHASE.md. Actual Hall landings up to289.39px from selected source; 248 arrivals six maps with real source provenance. Shared local exit FX and connecting trace; no timing/placement/AI changes, visual acceptance pending. Headless route2565/2565. Prep uses inline pre-native renderer; phase transitions verified on seven maps. P0 phase-specific variance replay and P1 common prep renderer next. DBD mode active; no new FPS/build/export.


## Physical portal march / inline forest reuse
ENGINE6_PORTAL_MARCH.md supersedes rejected exit FX. Hall 62 real units via6 lanes,11 waves, max initial40.79px vs289.39px,2.3833 game seconds,2816 move steps. Route103181/103181, mixed139/139, forest182/182. Inline forest point evaluations35->5, no new FPS. Other maps old safe placement; fallback if plan infeasible. Actual visuals and intentional Hall baseline migration pending; no live measurements or build while DBD active.


## Immediate portal class AI candidate
See ENGINE6_LIVE_PORTAL_RELEASE.md. User rejects precombat formation wait. Explicit native pending/one-time release source and script accepted-prefix scheduler implemented. Queue79/79, old DLL route96/96; new C++ not built/tested, default not changed. Hall opt-in only with capability. Blocked-mouth and early victory progress proof required before enable. DBD mode continues; no live FPS/build/export.


## Portal congestion and early victory candidate
ENGINE6_PORTAL_CONGESTION.md: queue128/128, default route96/96; blocked120 ticks ->24 probes, five living units preserved in reserve transfer fixture. Local idle yield and post-clear reserve fallback source implemented, new C++ and opt-in actual route unverified, default unchanged. DBD mode active. Next new DLL and actual Hall acceptance then preparation renderer.


## Immediate Hall combat playable default
ENGINE6_HALL_IMMEDIATE_DEFAULT.md: actual issue old pre-import early return and uncompiled opt-in candidate. Normal Hall temporarily uses existing shared script role owner for entire room, no muster. Enemy first boundary tick, allied action before reserve drain. Dev56/56,50/62 in3s/14 waves; default route103/103, forced early defeat18 released/44 carried,77 after recruitment, boss native reached. Native DLL unchanged, no FPS/visual claim, DBD active. Next verified native default and other maps, then preparation/render priority.


## Hall immediate-combat compatibility cost
See ENGINE6_HALL_COMPATIBILITY_PERFORMANCE.md. User reports low FPS; confirmed native AI/renderer/world packet bypass, HUD unchanged. Mouth distance tests1694->176 +77 bounds, five logical frames325 unused occluders->0. Work80/80, dev56/56, route103/103. Current native DLL unchanged; measured FPS and native acceptance pending explicit DBD release. Prioritize native owner restoration with immediate release.


## Native ownership contract
User rejects whole-room GDScript substitute. AGENTS mandatory contract, fail-closed native import, strict default seven-map gate integrated before rendered validation. Python6/6, strict85 checks/2 expected failures at Hall (5 verified, boss not reached), normal smoke103/103. Current compatibility debt remains temporarily playable but release blocked; native rebuild/default/real FPS pending explicit DBD release. See ENGINE6_NATIVE_OWNERSHIP_CONTRACT.md.
