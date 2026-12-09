# Independent battle core (experimental, non-parity)

The existing campaign and previous benchmark modes remain authoritative.
Engine 5 is a separate open-field diagnostic. It is not a performance
comparison of equivalent AI or equivalent graphics.

- One-time roster upload, stable IDs, native SoA, fixed 60 Hz simulation.
- All five ordinary roles have independent prototype behavior, using
  existing constants where possible. Guard escort, shot windup, melee,
  healing, raising and reactive wards are implemented. Exact tactical
  behavior (approach reservations, cover, rear safety, coordinated ward
  planning, fire prediction, pursuit, support/item effects, boss/player
  interactions and stage transitions) is NOT ported.
- Shared swept-circle contact math is used by both projectile paths.
  The existing full BulletSimulation (guided shots, barriers, player,
  boss, etc.) is not yet integrated into the independent core.
- Native worker uses bounded asynchronous tick requests and immutable
  double-buffer snapshots. A retained reader causes copy-on-write.
  Main thread does not join or wait during render. Shutdown joins.
  Requests rejected by backpressure are retried, and pending/accepted/
  completed counters are reported. If simulation falls behind, report
  FPS must not be interpreted as stable 60 Hz gameplay.
- Native sprite renderer consumes the snapshot directly, reusing game
  atlases and pose kernel. Corpse/rise art, original ward/shot/heal
  effects, rings and exact draw ordering still require parity work.

## Validation gates

1. Run native independent_battle_test: deterministic serial/threaded
   checksums and ordered events for 200/500/1000 units; held-snapshot
   lifetime, duplicate IDs, damage/heal/raise and projectile contact.
2. Run F10 Engine 5.0 comparison and diagnosis (9): baseline, Engine 2/3/4,
   bridge timings, independent serial/threaded/no-troops, baseline.
3. Run release helper with the actual Godot executable and templates:
   tools/benchmark_engine5_release.ps1 -GodotExe <path> -Counts 200,500,1000
   This creates a separate exported Release build and compares renderers.
4. Before enabling the new core in gameplay, port exact rules and compare
   per-tick state and ordered events to the original engine, including
   all campaign maps, units, skills, AI, projectiles and effects.
   Serial/threaded equality of the new core is not legacy parity.

All previous performance reports are preserved. No Godot launch is
performed by the implementation itself.

## Courtyard integration baseline

- In developer mode, open F10 and select **Engine 5 안뜰 100 vs 100 (지형 실험)**.
  The ordinary courtyard entry still runs the existing battle. The user
  argument `--engine5-courtyard-play` (after Godot's `--` separator) also
  opens the Engine 5 courtyard. The actual courtyard scene hosts a 100 vs 100
  match, a movable player with a basic shot, and a win/loss indicator.
- The stage is isolated from campaign progression and saving. Native troop
  movement sweeps body circles against the courtyard's solid footprint
  edges. In the F10 playtest, a troop that hits an edge can choose a
  reachable endpoint waypoint and retry on a cooldown. This is local
  steering; it does not find routes through complex obstacle layouts.
  The F10 tactical variant also spaces nearby troops from both armies,
  distributes melee approaches, and makes ranged troops seek clear sightlines.
  Terrain now blocks melee contact and can intercept projectiles before
  they hit a unit. Enemy projectiles can also hit the player body.
  Native soldiers currently render above scenery,
  and enemies still use troop targets. Player melee damage, defense,
  legacy skills, boss interactions and progression remain disconnected.
- Capture each migration step with
  `benchmark_campaign_release.ps1 -Exe <release-exe> -Stages courtyard -Counts 200 -Modes engine5_detour,engine5_cover,engine5_player,engine5_detour -Seconds 5`.
  The default is headless. Compare the same Engine 5 mode before and
  after each rule addition using native completed/requested ticks,
  physics p99, native compute and snapshot publication times.
  `detour_requests`, `detour_found` and `detour_us` measure the local search separately. Treat
  the legacy roster as a reference with different rules. Compare
  presentation and GPU cost separately with an actual renderer.


## Central director (experimental, deliberately different AI)

The director is a new opt-in strategy for the independent native Core, not
a rewrite of the campaign's authoritative BattalionBattle. One owner keeps
both teams in a data-oriented store. Every six physics ticks it builds
multi-source 96px grid fields for enemies, rear escorts, wounded and dead
units, plus shared projectile danger. Terrain links are precomputed. The
field provides a representative target and next cell; individual bodies
execute commands at 60Hz with local crowd spacing, terrain and projectile
contact, attack windup, shield facing, HP, healing and delayed revival.
No per-body full enemy/escort/patient scan is used in the director path.
The same cell can assign several bodies the same target; these are
approximate tactics, not legacy combat parity.

- F10 **중앙 통제 전쟁 테스트 (실험)** uses director_serial and the chosen
  roster size (up to 1000 vs 1000). Existing 전쟁 테스트 실행 remains unchanged.
- F10 **중앙 통제 안뜰 100 vs 100 (플레이 실험)** uses the existing courtyard,
  isolated from campaign saves and progression. WASD and basic left-click
  player shots, hostile projectile contact and terrain are connected.
- CLI: --combat-profile=2000 --combat-profile-mode=director_serial
  --replenish --uncapped --war-seconds=5; director_thread uses the worker.
  Use engine5_core_serial as the comparable prototype, not the full campaign.
- CLI: --campaign-profile=courtyard --campaign-mode=director_courtyard
  --campaign-count=200 --campaign-seconds=5 --campaign-headless.
- JSON independent_core_counts includes director_updates, director_cells,
  director_commands and director_us, plus completed/requested ticks and
  compute/publish totals. A high display FPS alone does not prove 60Hz.
- tests/native/central_director_test.cpp checks the command path, healing,
  raising, player projectiles, blocked terrain and deterministic worker
  execution, and compares 200/500/1000/2000 units in alternating 3-repeat
  600-tick CPU trials. The two modes do not produce identical outcomes.

Limitations: only five standard roles; no giant skeleton or knight, no
full player-target tactics, boss patterns, item/relic/skill effects,
campaign recruitment or stage-clear integration. The native renderer
does not yet reproduce all effects or draw ordering. The approximate
grid may produce concentration around representative targets or miss
narrow routes. Per-projectile target scans remain. Do not switch normal
campaign to this core until these gameplay and visual issues are tested
and the required integrations are complete.


## Campaign director bridge (actual playable maps)

The F10 campaign selector has **기존 캠페인 AI** (default) and
**중앙 통제 캠페인 AI (실험)**. Select either, then choose a regular map,
not the independent Engine 5 experiment. The choice follows normal stage
transitions. All gameplay state remains in BattalionBattle/Soldier and the
existing arena; no independent Core is stepped in parallel.

- campaign_director.hpp: one packed snapshot call each ~0.1 seconds.
  Both teams share multi-source 96px target, escort, injured and grave
  fields; bounded neighboring cell searches and assignment load penalties
  distribute targets. Wounded/grave reservations are unique per plan.
- campaign_director.gd: cache target and movement orders; respect live
  targetability, deployment and support reservations. Reuse shield incoming
  direction by cell. Boss hazard broadphase caches a conservative cell
  query and runs exact escape calculations only when needed.
- Execution still uses normal terrain navigation, SoldierFire, melee
  contact, shield reduction, heal channel, resurrection and knight
  special attacks. Knight flank route/guard checks and sentry behavior
  remain legacy. Same HP/soul/item callbacks, loot carrier state,
  deployment, recruitment, stage transition, player skill and boss
  systems. No feature duplication or HP mirror.
- CLI A/B: --campaign-profile=courtyard (or duel) --campaign-count=200
  --campaign-mode=safe (or director_campaign) --campaign-seconds=5
  --campaign-headless. These use the actual map and existing gameplay
  loop, but a controlled replacement roster and no player input. Headless
  results are AI/physics CPU timings, not rendered gameplay FPS.
- F10 **실제 캠페인 맵 성능 기록 (최대 20초)** starts at live combat,
  keeps the original roster and player controls, writes a live_* report
  after 2s warmup and up to 20s measurement. Pause, transition and combat
  end save any available measured frames; no samples before warmup means
  no report. No FPS settings are changed and the game does not quit.
- tests/campaign_director_test.gd -- --dev-maps tests native assignment,
  ordinary map entries, live AI orders, death/loot, recruitment and next
  map, legacy selection and live recording. --legacy-control exercises
  the corresponding maps under legacy AI for cleanup comparison.

Limits: approximate tactics (12 representatives per field cell, bounded
neighborhood, soft concentration penalty rather than a strict slot cap),
shared targets and simple lateral ranged movement are not guaranteed to
match old combat outcomes. Local steering and obstacle navigation remain
GDScript, not a shared terrain flow field for the real campaign. Knight
execution/route and preparation, sentries, victory behavior remain
legacy. Full performance target and visual/gameplay acceptance remain
open; default AI stays legacy until real gameplay approval.


## Campaign director execution (second stage)

F10 offers three AI selections: legacy campaign, central director + batch
execution (experimental), and previous central director execution. AI
selection is carried through the regular stage transition. Default normal
campaign stays legacy. Optional render batching is a separate checkbox
(default off); uses existing ordered sprite batch/atlas and tick pose cache
for eligible plain bodies, not a replacement renderer.

- Shared route field: at each 10 Hz director update, native reverse BFS
  groups blocked destinations by 72px destination cell and rounded-up
  clearance class, sharing terrain connectivity within the batch. 32
  fields per clearance class maximum. The exact legacy geometry checks
  candidate waypoints and constrains every actual obstructed movement.
  Terrain revision, stalls, unsupported paths, and emergency goals fall
  back to the original solver. Open field skips route search entirely.
- Spatial spacing: at most 20 Hz, one packed snapshot of active soldiers
  builds 36px cells, max 48 sampled neighbors per unit (rotating windows
  in dense cells). Individual contact, attack, and terrain safety remain
  authoritative. Coincident centers get deterministic opposite pushes.
- Ordinary approach and non-emergency ranged/shield motion commands
  execute through a single packed native integration call per physics
  tick. Open-field safe position commits bypass identity geometry checks;
  other movement uses existing exact movement collision. Dead/stunned/
  displaced bodies reject stale motion. Special attacks, emergency
  movement, treatment/casting, knight/sentry logic remain synchronous.
  Ranged release happens after movement commit; invalid/out-of-range and
  cooldown targets skip shot construction, retaining cancellation.
- This is not full native physics: local terrain resolution, special
  abilities, rear safety, damage and most authoritative state remain in
  GDScript. Simultaneous movement and bounded spacing can change tactics.
- Compare CLI --campaign-mode=director_campaign vs director_execution,
  --campaign-profile=courtyard or duel, --campaign-count=200/500/1000/2000,
  --campaign-headless --campaign-seconds=5. Count >200 uses a compact
  multi-row replacement roster within the original map. 2000 in a narrow
  courtyard is an extreme stress test and is not a real campaign roster.
  --no-director-flow, --no-director-spacing, --no-director-batch and
  --no-director-execution isolate paths. --campaign-render-batch or the
  F10 checkbox enables rendering experiment; rendered comparison remains
  necessary. JSON director_execution_stats counts batch calls, movements,
  validated route candidates (including direct paths), fallbacks and
  fire skips. Profiling timings include bridge and execution overhead.
- Native API validation covers integration versus ordinary steering,
  near/coincident spacing, wall detour, closed wall fallback and invalid
  input. Fixed 12 melee/6 ranged stationary boss fixture verifies attack
  participation, swings, releases and melee damage. Full campaign tests
  still check map switches, loot, recruitment and stage transition.


## Resident movement store (data-oriented migration checkpoint)

F10 has a fourth selection, **데이터 지향 상주형 실행기 (실험)**.
It extends the campaign director batch path, not the independent Core.
The normal campaign and previous director execution remain selectable
and unchanged by default.

- CampaignResidentWorld owns stable numeric slots and contiguous native
  position/velocity/deadline arrays between ordinary movement steps.
  The existing Soldier still owns authoritative gameplay HP, collision,
  special movement, status, inventory, death, rewards, and progression.
  Each ordinary movement request references its slot; initial pose and
  subsequent deviations (terrain correction, lunge, blink, stun, etc.)
  are sent as sparse patches. A failed batch clears the resident cache
  and falls back to the original stateless integration.
- The native deadline queue wakes ranged cooldown slots and ignores
  outdated timer entries using versions. The authoritative cooldown and
  warning checks remain as guards. This does not replace melee windup,
  healing, spell or other game timers. Targetability revisions can
  request an earlier central plan (at most 20 Hz; regular plan 10 Hz).
- Exact stationary native integration is skipped. Idle cleric movement
  with no treatment/cast target may join the batch; emergency movement,
  treatment and actual resurrection remain synchronous. This changes
  movement ordering; it is not universal combat parity or distance LOD.
- The existing central planner and flow field are reused. Its roster
  snapshot, per-body requests and per-body result projection remain in
  GDScript; only movement pose and deadline arrays persist in native.
  No native authoritative HP, full collision/attack simulation,
  general LOD, multithread/SIMD migration or new renderer is claimed.
- CLI A/B: --campaign-mode=director_execution vs director_resident with
  --campaign-profile=courtyard or duel --campaign-count=200
  --campaign-seconds=5 --campaign-headless. Three alternating final-code
  runs per mode/map. Native statistics include processed members, pose
  patches, stationary skips, timer updates/wakes and fallbacks. Counts
  include warmup; they are not equal to measured-window timing samples.
- Final 200-body AI CPU comparison: courtyard 5.802 -> 5.955 ms
  (+2.64%), duel 7.793 -> 7.210 ms (-7.49%). Duel minimum live counts
  differed substantially (legacy batch 190 each run, resident 114/163/182).
  No consistent performance win or rendered FPS claim. Keep opt-in.
  Data transfer reduction alone cannot remove the remaining GDScript
  object processing and collision/event projection costs.
- Native movement equivalence, corrected pose, replaced deadline,
  missing/duplicate slots, reset, ordinary map progression, loot,
  profiling and fixed boss participation verified by campaign_director_test.


## Native melee action phase (campaign migration checkpoint)

F10 now offers **네이티브 해골병 전투 (실험)** (index 4). It uses the
existing central director and stateless batch movement for other roles,
not the experimental resident movement cache. Normal campaign defaults
and prior selections remain unchanged.

- CampaignMeleeWorld uses stable slots and contiguous native facing,
  windup, ready/recovery, lunge and configuration arrays. Reuse the
  SkeletonStateKernel classification; update static per-role parameters
  and the resident brain only on initialization or legacy revision change.
- One native phase per physics tick executes all eligible normal weak
  skeletons across both teams (not one call per squad). Movement, chase,
  contact, windup, cooldown, stun, recovery and strike scheduling happen
  in native. Open field integration/clamping stays native; obstructed
  movement uses validated shared route waypoints and the exact existing
  terrain contact adapter. Urgent boss avoidance remains synchronous.
  Successfully processed units are skipped in the ordinary role loop.
- External damage, status, revival, movement and render state are still
  authoritative in the campaign objects where applicable. Read-only
  native action state is projected to the existing brain for legacy
  rendering/compatibility. Changed brains are patched by full instance ID
  and revision. A rejected packet clears the native state and falls back
  to the original AI. Simultaneous native movement precedes due strikes;
  those strikes revalidate current HP, target, facing and contact using
  BattleMelee and existing death/soul/item callbacks. This can change
  event ordering and actual fight outcomes; it is not full legacy parity.
- CLI A/B: --campaign-mode=director_execution vs director_native_melee
  with --campaign-profile=courtyard or duel --campaign-count=200
  --campaign-seconds=5 --campaign-headless. The same initial replacement
  roster and actual map gameplay loop are used, no player input. The
  ai_director_native_melee timing includes packing, native execution and
  legacy result/event application; do not add it to battle_ai_total.
  JSON director_execution_stats.native_melee includes action counts,
  slots, brain uploads, moves, strikes and fallbacks. Counts include warmup.
- Tests cover persistent native windup, strike/recovery, stun, revision
  reset, invalid slots, stage clear, actual-map integration, fixed boss
  melee and ranged participation and the existing nine regression suites.
  Native HP ownership, giant skeleton and other role migration, fully
  native obstacle contact, damage, event-only projection, general LOD,
  threading, SIMD and native render packets are not delivered by this
  checkpoint. The bridge still projects per-unit movement and attack
  state, so a native compute win is not necessarily an end-to-end win.

Final measured AI CPU (ms/tick, 200 units, 3 repeats): courtyard 6.092 -> 6.082 (-0.16%); duel 7.486 -> 7.868 (+5.11%); no consistent performance improvement, keep experimental. Regression suites all passed. Existing cleanup warnings remain in repeated map test. Report: performance_reports/native_melee_20261209/summary.json (local ignored).


## Engine 6.0: authoritative native campaign combat checkpoint

- F10 mode index 5 selects Engine 6.0 on actual LordGate approach, courtyard and hall maps. Other maps and the boss duel use the explicitly labelled previous engine. Default remains unchanged. Deployment completes before native combat starts.
- Import the stage roster once into the independent native SoA core; run synchronous native movement, targeting, spacing, attacks, projectiles, health, healing/revival and death. The original Soldier records are dormant during combat, except for sparse events/loot carrier metadata. No full per-tick roster upload or export and no legacy battle advance. Native snapshot renderer submits retained canvas items directly. It is not yet visual parity or a full shared sprite batch.
- Death/soul/loot callbacks and final roster handoff preserve existing recruitment, stage clear and transition. Item health/power/rate updates are discrete commands. Native basic player shots, movement and dash work; other weapons, shield, Q/E/F, upgrade/inspection, special item/relic mechanics, exact knight behavior and boss patterns are not migrated. Some role behaviors and animation/terrain occlusion differ. No new parallel or LOD execution.
- CLI: --campaign-profile=courtyard --campaign-mode=engine6 --campaign-count=200 --campaign-seconds=5 --campaign-durable-roster; use --campaign-headless for CPU-only capped run. Compare with director_execution. Durable mode sets the same roster HP and protects the player in both engines; it is a benchmark-only setting.
- Headless checkpoint (before final stat patch): AI ms/tick at 200/500/1000/2000: 6.979/19.847/38.147/85.737 -> 0.329/0.754/1.396/2.694. All units survived. 200 is three repeats, larger one each. At 2000, 59 -> 300 measured physics ticks in 5 seconds.
- Final DLL FHD windowed uncapped render runs (one pair each): 200 units 53.70 -> 606.15 FPS; 1000 units 3.00 -> 387.60 FPS. Not equivalent rendering/combat workloads; not a final-game FPS promise. Legacy visible counters are not populated by the native renderer.
- Engine6 campaign tests 45/45 and nine existing regression suites passed. Real map start, native HP/damage/event ownership, zero legacy battle ticks, rare item, soul payout, recruit once and next-map import verified. Visual quality and all gameplay features still need acceptance. Raw JSON and summary: performance_reports/engine6_20261209/summary.json (ignored local).
