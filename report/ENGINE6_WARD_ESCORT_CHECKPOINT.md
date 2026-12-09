# Engine 6 ward and escort restoration - 2026-12-10

Baseline: 46266b9. Goal: full replacement of old combat engine without losing gameplay, balance, presentation or performance. Priority 1 continues; not full role parity or default release.

## Implemented
- Removed campaign mage radial immunity. Native curved ward uses nine points, half-span 74 px, depth 30 px, HP 19.2, lifetime 3 s, windup 0.12 s, cast reach 615 px, cooldown 4 s. It follows its protected target and survives caster death. Pending cast cancels if invalid or interrupted; rechecks forecast on deployment. No legacy AI or wall simulation in parallel.
- Incoming projectile and ranged windup prediction checks first threatened body, terrain, shielding, existing ward and projected curve intersection. One reserved ward per target. Forecast rays distributed over four physics ticks by stable source/serial; active wall broadphase uses a small list or grid. No need for each mage to scan every projectile.
- Native swept capsule contact orders ward, terrain, body and player shield. Ward HP is consumed; subsequent projectiles pass after break. Laser and flame use the same wall geometry, flame damages each touched wall once. Snapshot draws pending/active segments with HP-dependent opacity. Rendering is not final art.
- Imports original squad escort index and rear depth (17 columns; earlier 7/10/13/15 formats retained). Guard group updates at director cadence, aligns facing toward threat, keeps 31 px slots and compacts on death; paired ranged units can return behind the line. Basic group anchor uses average rear position.
- Deliberate difference: previous campaign mode disables legacy wards; Engine 6 enables native wards per approved gameplay restoration goal.

## Validation
Windows x64 release DLL build passed; campaign 122 checks, zero failures (104 before). New tests cover one reserved ward on ally, nine-point geometry and HP, projectile block, rear laser, flame single damage, front laser, break and next projectile, caster death, expiry, interrupted cast, escort metadata, line slots, front facing and dead-slot closure. Gate/courtyard/hall 50/62/77 units, 61 ticks each, legacy ticks 0; old tests retained.
Legacy AI role optimization (45), boss projectile contact (123), Engine 4, army simulation, battle spatial queries all passed. Spatial queries emitted exit RID/ObjectDB/resource leak warnings identical to 9d1c475 baseline (exit 0); not fixed. Prior knight blocked-route and Rect2 warnings remain open. Interactive visual validation not performed.

## Performance
Same machine, headless courtyard durable roster, 5-second sample, 60 Hz physics, ~120 paced FPS, no active player input. Historical previous checkpoint vs intermediate full forecast vs final four-phase forecast. Different shot/position workloads, not controlled identical-workload A/B. No GPU FPS claim.

| Units | Previous AI mean ms | Intermediate AI mean ms | Final AI mean ms | Final physics mean ms | Final AI p95/p99/max ms | Final AI >8.33 ms |
|---:|---:|---:|---:|---:|---:|---:|
| 200 | 0.276 | 0.300 | 0.333 | 0.450 | 0.555 / 0.680 / 0.746 | 0 |
| 1000 | 1.327 | 1.348 | 1.596 | 1.740 | 2.762 / 3.328 / 8.338 | 1 |
| 2000 | 2.439 | 3.047 | 2.666 | 2.780 | 4.047 / 4.643 / 5.960 | 0 |

2000 intermediate p99 9.778 ms, maximum 11.212 ms, 10 AI samples >8.33 ms; final max 5.960 ms, zero such samples. Mean increased vs previous due to feature and workload changes, within earlier 2 ms/4 ms mean targets at 1000/2000. Raw JSON in performance_reports/engine6_ward_escort and engine6_ward_escort_final; compact evidence in report/engine6_evidence/engine6_ward_escort.json.

## Remaining priority 1
- Ward planner: complete multi-lane risk scoring, alternative offsets, forecast remaining wall HP across multiple shots, exact cast motion/close-threat cancellation, all special projectile and player shield interactions, original break effects. Forecast uses bounded linear prediction, not full legacy planner.
- Shield formation: fallback/rejoin and automatic re-pairing after escort loss, exact original rear slots and routing, individual threat facing.
- Skeleton and giant: approach reservation/interception/lunge, exact melee states.
- Ranged: squad volley, pursuit range, rear safety.
- Knight: dodge and exact guard routing; sentry: golem lure; cleric: precise safety/approach and revival modifiers.
- Full parity and stress tests. Then priorities 2-8: player evolutions and skills; boss/all maps; visuals/UI/audio; progression/items/save; regression; default switch; old engine cleanup.

Old selectable and default engines unchanged. Existing unrelated local edits preserved.
