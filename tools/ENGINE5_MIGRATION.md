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
