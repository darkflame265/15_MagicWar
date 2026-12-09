# Engine 6 role parity checkpoint - 2026-12-10

Goal: replace the old combat engine across the entire campaign without losing gameplay, balance, presentation or performance. Baseline c19b573. Priority 1 advanced but NOT complete; default engine unchanged.

| Role | Implemented | Remaining |
|---|---|---|
| Skeleton | Legacy undead damage/rank, initial attack rate | Reserved approach rings, interception/lunge, attack cancellation and special states |
| Giant | Local grid sweep instead of whole enemy scan, undead damage | Exact approach planning, lunge, movement/animation parity |
| Shield | Faces player and protects rear escort without an opposing army target | Exact formation, guard assignments and retreat |
| Archer | Predicted aim, 0.20 s lock, cooldown, local melee retreat, obstacle firing post, rank/item scaling | Squad volleys, pursuit ranges, rear-safety geometry and warnings |
| Mage | Same ranged logic and 4 s ward cooldown | Actual ward forecast, 0.12 s casting, target-protecting wall geometry, HP and lifetime |
| Cleric / grave priest | Unique persistent reservations, health-band priority, timeout, channel/reconnect, follow hysteresis, eligible graves and safe landing | Exact threat-based posts, route failures, all grave candidates, item haste and sealed-stage policy |
| Knight | Local reachable target review, whirl tracking/cancel, short pursuit dash, iron will at 50% HP for 3 s once per life, undead damage | Full route/guard geometry, projectile dodge, exact attack edge cases and visuals |
| Sentry | Predicted interception/pursuit, removes artificial X-side gate | Golem lure and complete targeting/telegraph |

Existing treatments reserved before new selection. Rising bodies share grid but are not targetable; priest landing searches 16 px x 4 rings / 16 directions and checks terrain, player, local bodies. Non-undead and undeployed corpses excluded. Ranged aim refreshes until lock. Old host 7/10/13-column inputs still work; live campaign uses 15 for rank/rate. Discrete rank update supported. No per-tick whole roster exchange.

## Validation
- Native Windows x64 template_release build passed.
- Engine 6 campaign test 104 checks, zero failures (previous 80): two distinct persistent treatments, rate, grave eligibility/landing/rise, iron will expiry, late aim movement, rank damage/update, pursuit dash and left-side sentry. Actual gate/courtyard/hall 50/62/77 units, 61 ticks, no legacy ticks. Prior weapon, skill, recruitment, loot and transfer checks retained.
- Existing AI role optimization 45 checks, knight mobility, skeleton approach, skeleton scale and Engine 4 tests passed.
- Known legacy knight blocked-route test failure and Rect2 warnings documented in ENGINE6_RESTORATION_CHECKPOINT.md not addressed. No interactive visual acceptance.

## Performance
Historical c19b573 baseline from previous checkpoint (200 average of two runs); final build measured on same machine, durable roster courtyard, 5 s sample, 60 Hz physics, ~120 paced headless FPS. No active player input. Workload differs because restored AI changes movement/shots/damage; not identical-workload A/B or GPU proof.

| Units | Before AI ms | After AI ms | Before physics ms | After physics ms | After AI p95 / p99 ms | Peak bullets |
|---:|---:|---:|---:|---:|---:|---:|
| 200 | 0.326 | 0.276 | 0.429 | 0.390 | 0.489 / 0.635 | 57 |
| 1000 | 1.489 | 1.327 | 1.607 | 1.464 | 2.247 / 2.687 | 242 |
| 2000 | 2.654 | 2.439 | 2.759 | 2.562 | 3.579 / 4.327 | 378 |

Raw JSON: performance_reports/engine6_role_parity_final/. Intermediate run in performance_reports/engine6_role_parity/. Full roster retained, legacy_ai_ticks=0.

## Remaining order
1. Finish actual role parity: ward forecast/walls, exact melee/formation/routing, dodge, rear safety/volley/pursuit, golem and support.
2. Complete weapon evolutions, guided/chain/shell/beam, shields, skills and resurrection.
3. Native boss and all combat maps.
4. Full presentation: atlas states, telegraphs, grave/rise, HUD, sound.
5. Complete progression, army composition, item/relic procs and saves.
6. Full functional, active-skill, visual, long-run and performance regression.
7. Default switch after acceptance.
8. Remove obsolete combat code after recovery checkpoint; preserve noncombat GDScript, tests and evidence.

Existing default and selectable old engines preserved.
