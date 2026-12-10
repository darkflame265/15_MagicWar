# Engine 6 shield contact ordering and retired item/relic cleanup

Baseline: 2f74df2. User's 2026-12-10 instruction supersedes all earlier item and relic migration plans. Do not resurrect old equipment, relics, type/set powers, or rewards. Only implement items explicitly designed by the user in a later request.

## Removed from both engines

- All 18 ordinary equipment definitions and 3 relics, their icons/import metadata, catalog, inventory, effects, reward scene, world drop and rare loot carrier code. Removed the TAB artifact/inventory tab, F10 forced loot option, HUD inventory/set notifications, reward-pause flow, and loot sound. Existing item-specific tests removed; new negative tests verify absence and ordinary kill/upgrade behavior.
- All old item and set-power contributions to army and player health, damage, attack cadence, mana, walls, lightning, skill cooldown, soul and gold rewards, resurrection speed and haste, extra projectile procs, death bursts, last stand, and ring heal. Native resurrection item configuration, haste timer and its prior tests removed. Revive duration returns to the original 0.40 s; retain solid-footprint landing, staged 20-per-tick/1500us budget, and victory handoff fixes.
- Crown temporary unit generation and temporary roster exclusion removed; original stage-clear permanent recruitment remains. Renamed its once-only corpse marker to recruitment_claimed. No Grimoire auto fire or Mirror retaliation. No current item or relic acquisition route.
- Keep ordinary army rank/formation, weapon and skill unlocks, player upgrades, support skills, mana, soul and gold economy, chest gold and standard boss clear rewards. Generic native unit-stat/attack-rate fields used by the existing engine and fixtures are not an item catalog or set system. Earlier reports remain historical records, not implementation requirements.

## Shield chronological contact parity

For current straight hostile projectiles, resolve a shield-only candidate pass before mutating projectile damage state. Compute swept contact using the shield's previous center and actual fractional projectile duration, include shots starting inside the filled area at time zero, respect earlier terrain/body contact for exterior shots, and sort by contact time in seconds with original stable spawn order as tie breaker. Consume existing rounded 1-3 mana cost until it reaches zero or insufficient mana collapses the shield. Record impact normals/positions in chronological order. Absorbed shots are skipped by the ordinary projectile loop, other shots continue their previous terrain/body/dash processing. Skip candidate pass when shield inactive or mana zero. This does not change shield radius, cost, drain or cooldown. Current campaign hostile shots are straight; no generic future enemy-guidance guarantee. Full global same-tick body damage ordering is a separate remaining parity task.

## Verification

Windows release DLL rebuilt. Engine 6 headless and OpenGL Compatibility (RTX 3060 Ti) 427/427 each. Previous 423 checks included now-deleted item tests, so totals are not a like-for-like increase. Added three matched legacy BulletField shield cases: boundary versus interior time zero, two strictly positive boundary contacts in reversed order, equal time spawn-order tie. Verify selected source, hit position, mana collapse and projectile count. Existing dash, shield interior and map handoff checks remain. Test actual arena 4 remaining TAB tabs, deleted resource files, ordinary kill without reward pause, base HP/mana and 0.4-second E rise. One intermediate GDScript indentation error fixed before final tests.
Regression: AI roles 45/45, boss projectile contact 123/123, legacy shield area 13/13, dash 67/67, crowd melee 31/31, undead stats 48/48, inspection data 327/327, inspection 34/34, soul economy pass, campaign director 912/912 (exit 0). Director test emitted exit-time warnings for 7 RID allocations, 625 ObjectDB instances and 46 resources still in use; not classified as a new regression without a paired baseline run. No manual visual approval or full active-shield stress measurement. Old item tests intentionally removed, not counted as passes.

## Performance

Five-second headless courtyard durable roster, 60Hz physics; no scripted player attacks or active shield. Prior measurement from 2f74df2; not controlled paired A/B.

| Units | Prior AI mean ms | Current AI mean ms | Current physics mean ms | Current AI P95/P99/max ms | AI >8.33ms |
|---:|---:|---:|---:|---:|---:|
| 1000 | 0.804 | 0.825 | 0.895 | 1.493 / 1.859 / 2.047 | 0 |
| 2000 | 1.723 | 1.716 | 1.789 | 3.466 / 3.771 / 4.715 | 0 |

Zero legacy AI ticks in both current samples. Mean targets remain met. 2000 P99 decreased from 4.591 to 3.771; no causal performance claim. Evidence engine6_evidence/engine6_shield_no_items.json.

## Revised next priorities

1. Active Q lightning terrain contact and exact stun/iron-will behavior. Player damage batch: match largest same-tick hit, ordinary support reduction, invulnerability and hit feedback. No retired item/relic reduction or last stand.
2. Remaining current active weapon/skill and mixed-role AI parity; E congested-grave and active shield stress, animation and visual checks.
3. Civilian/all current battle maps, boss battle authority, audiovisual/animation, ordinary progression/campaign/save, actual active combat FPS and regression verification. No item/relic migration, no new item design without explicit user specification.
4. Default F5 switch only after verification, then old engine cleanup at stable checkpoint. One native authoritative combat owner with GDScript UI/input/campaign, no duplicate AI; provisional AI means 2ms/1000 and 4ms/2000; actual 120 FPS still to verify.

Default F5 and supported native maps remain unchanged. Preserve unrelated user changes.
