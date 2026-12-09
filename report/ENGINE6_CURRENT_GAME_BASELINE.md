# Engine 6 current-game correction / revised migration plan
Reference commit fc8bd4b, default campaign (not development preview modes). User clarified: no old simultaneous volleys, no special knight shield bypass. This report supersedes earlier restoration plans wherever they conflict with the current gameplay. Earlier measurements remain historical evidence, not a specification.

## Current default path audit
| Feature | Active source / configuration | Disposition |
|---|---|---|
| Troop mage ward | arena.gd _configure_campaign_paths sets battle.wards.enabled=false; battalion_battle.gd calls wards.advance only if enabled | Disabled. Stop native casting, prediction, absorption and visual activity. Player shield stays separate. |
| Group volleys | battalion_battle.gd normal loop calls individual.advance, then advance_mobile_fire -> SoldierFire.advance_mobile; _advance_volley remains in old path | Removed native group scheduling from active campaign. |
| Aim commitment | SoldierFire.advance_mobile recomputes warning and shot each tick; LOCK_TIME belongs to update_plan | Mobile aim updates through release; only player led, fallback to direct aim, per-unit readiness. |
| Group fire preview | arena.gd _group_fire_preview=false; opt-in --group-fire-stagger | Experiment, not default. |
| Pursuit | battalion_battle.gd pursuit.sync_individual, individual_combat.gd _reach and CHASE_SPEED=238 | Keep current ranged assignment and ballistics. Correct 320 to 238 for assigned ranged. Full shield/cleric assignments and lone-player behavior still incomplete. |
| Guard | individual_combat.gd _guard_post_ai_impl, _neighbor_goal_ai_impl, _index_target | Replace rigid 31 px group slots and rear anchors with local protected-unit, threat and neighbor planning. Uses 230 support reach, 155/290 spacing, 135 neighbor reach, 49 neighbor spacing; not yet exact threat facing/routing parity. |
| Skeleton/giant | battalion_battle.gd soldier.skeleton.advance, skeleton_infantry.gd advance / reserve_melee_post / _intercept | Active; keep native approach, intercept and attack work, compare exact rules/conditional crowd option later. |
| Knight | battalion_battle.gd order.knight.advance, battle_knight.gd whirl/thrust/dash, Soldier.check_iron_will | Active attacks; retain. knight_dodge.gd no live reference; do not port. User excludes separate shield bypass tactics. Some old path routines still live; distinguish ordinary collision/navigation from gameplay additions. |
| Sentry | battalion_battle.gd _advance_sentries includes player.x >= post.x - 90 | Restore left activation limit; keep one chosen sentry and normal attack behavior. |
| Golem | arena.gd KEY_E calls spells.summon only if tactics != null and combat active | Test/tactics mode, not ordinary campaign E resurrection. Do not add golem lure to default migration based on the existence of code. |
| Cleric/grave priest | individual_combat.gd advance, clerics.advance_member, grave_priests.advance_member | Active. Keep, exact retreat and support/item effects not fully equivalent. |
| Player | arena.gd _arsenal_input, resurrection input, BattleWeapons, BattleSpells | Active current 1/2/3, Q/E/F, Shift, RMB. Compare current unlocks, evolutions and effects; native resurrection queue, crown, items, skill HUD, TAB etc not fully equivalent. |
| Maps/bosses | arena.gd _engine6_wants_map only LordGate maps without field_boss | Native gate/courtyard/hall only; remaining maps and bosses need port. |

## Applied correction
Native core no longer registers troop mages for ward planning or calls ward/volley schedulers. Existing unused implementation retained for final cleanup, not accessible in normal campaign. No forced squad slot construction. Individual guard local neighbor and protected-unit goals at director cadence; ordinary ranged/retreat shelter is local, not group slot. Independent shot windup .32/.60, per-shot cooldown 1.35/2.4 divided by item rate after release; mobile aim updates during windup and release, player lead with direct fallback; moving pursuit uses current 238 px/s. Restored sentry side limit. No changes to existing default engine, art, old selectable modes, or player shield. AGENTS.md now requires active-path audit and user approval for gameplay changes. No new knight dodge/bypass or golem feature.

## Tests
Release DLL built. Final campaign 189 checks, zero failures (previous 190; old invalid assertions replaced). Tests verify no troop ward, actual hit, no group scheduler, independent interrupted/recovered shooter, late aim update, separate guard positions, sentry boundary, plus actual gate/courtyard/hall no obsolete feature counters and zero legacy ticks. Existing AI role optimization 45, crowd melee 31, crowd spacing 78, Engine4, boss projectile contact 123, player shield area and knight mobility all passed. Earlier documented volley_map_reach_test, knight engagement and Rect2 issues not addressed. No live visual validation or exhaustive behavioral equivalence claim.

## Headless measurement
Durable courtyard roster, 5 s samples, 60 Hz, no active player input. Previous fc8bd4b historical vs final correction:
| Units | Prior AI mean ms | Final AI mean ms | Final physics mean ms | Final AI p95/p99/max ms | AI >8.33ms |
|---:|---:|---:|---:|---|---:|
| 200 | 0.324 | 0.271 | 0.344 | 0.387 / 0.513 / 0.745 | 0 |
| 1000 | 1.257 | 1.200 | 1.283 | 1.857 / 2.088 / 2.288 | 0 |
| 2000 | 2.773 | 2.355 | 2.435 | 4.048 / 4.441 / 5.531 | 0 |
All runs zero legacy AI ticks. Different behavior/workloads; not a controlled equal-gameplay A/B or GPU FPS guarantee. One intermediate 2000 spike 13.395 ms; final sample no spike above 8.33 ms, not guarantee for longer runs. Evidence engine6_evidence/engine6_current_parity.json.

## Revised priorities
0. Correct incorrect migrations and audit active paths. Main identified corrections applied; full per-map behavioral audit remains.
1. Current roles only: compare individual guard facing and pursuit membership (shield and cleric included), lone-player chasing, rear movement and mobile fire distinction, current skeleton/giant approach and exact attack timing, knight current attacks, sentry existing rules, support. Avoid adding any discarded or optional preview feature. Verify reference behavior in matched fixtures, not merely native self-tests.
2. Current player weapons/evolutions, resurrection queue, shield, skill effects, UI and unlocks.
3. Current boss and all active combat maps; preserve normal noncombat paths.
4. Current visual/animation/audio and UI.
5. Current item, growth, army composition, campaign and save.
6. Matched current-engine vs native behavior, active-combat stress, performance, visual and long-run validation.
7. Only after acceptance switch default.
8. Clean obsolete engine code and discarded experiments after checkpoint, preserve GDScript noncombat.
Goal: same current game, optimized single combat state owner, not a restoration of historical features.
