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
