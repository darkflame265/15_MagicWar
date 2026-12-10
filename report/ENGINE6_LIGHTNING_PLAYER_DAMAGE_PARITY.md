# Engine 6 lightning and player damage parity checkpoint

Baseline: baa20d2. AGENTS.md and ENGINE6_SHIELD_AND_ITEM_REMOVAL.md remain authoritative. No retired item, relic, set power, troop ward or obsolete group tactic restored.

## Active-path audit

BattleSpells.shoot launches Q at +24px, 1920px/s, 1.6 damage, 0.5s lifetime and existing six-second cooldown. The optional upgraded field uses the existing radius 145, reach 800, one-second stun and nine-second cooldown. Legacy BulletSimulation records lightning contacts against walls as impact kind 7 with segment-projected point, segment tangent and body -1. Body impacts use the body perimeter except guarded contacts. Arena._play_impact_feedback calls lightning impact presentation and BattalionBattle.hit_lightning; negative body is not a unit. BattalionBattle.stun_lightning cancels current mobile fire, treatment and knight attack, preserving cooldowns; stunned engaged sentries return. Soldier.check_iron_will triggers once at <=50% HP while alive, lasts three seconds, clears stun. Do not reintroduce knight projectile dodge or shield bypass.

Arena._advance_battle_weapons calls _hurt_player(max(largest projectile hit, charge damage, traveler damage)) once. Sentry contact damage adds in the early sentry phase, ordinary melee sets charge_damage to max. Current native-supported LordGate maps have no active boss/traveler damage. _hurt_player checks dash, post-hit immunity and durable benchmark protection before consuming existing SupportStatus shield; CombatTarget.health_after_hit rounds remaining HP and damage. SupportStatus aura is an ordinary retained profile upgrade, not an item. BattleUnlocks.select has a shop route and existing profile load; do not remove this system or add new acquisition routes.

## Applied

- Emit native Q impact at exact terrain segment point/tangent, body -1, and consume projectile without harming/stunning a target behind the wall. For body contacts use normal body-radius projection, retain guarded swept contact. Same existing Q damage, range, cooldown and stun duration. Field behavior and 12 visual contact cap unchanged.
- Replace broad stun reset with targeted interruption: mobile fire, existing treatment and engaged sentry state; preserve unaffected planning, fire cooldown, knight iron state and dash/thrust recovery. Melee interrupts pending attack. Iron threshold-crossing damage triggers immunity before stun application, and existing three-second once-per-life rule remains. No new mechanics.
- Collect per-tick player damage from projectile, ordinary melee and sentry phases without changing HP during the contact loop. Compare largest projectile, largest melee and early sentry sum at the end of the tick, independent of roster order. Apply once, native-owned HP and 0.5s post-hit immunity. Existing dash whole-tick suppression, shield mana and projectile lifetime rules preserved. Noncampaign core retains its immediate damage path.
- Import existing player support shield capacity and aura healing delta via one small per-tick command; apply health changes, support absorption and rounding once in native. Mirror only consumed shield capacity and flash via event. Full support block emits guard feedback but no HP loss or invulnerability; partial block uses remaining damage. Player aura pulse, heal and power use the existing shared SupportStatus logic, including initial remaining immunity transfer. This is not a port of old item effects. Existing ally aura effects are still not native-ported; do not claim complete aura parity.
- Player damage event includes contact axis and original damage number anchor, hurt sound and impact particles. Strongest hit presentation is used, not a replay of all original simultaneous contacts.

## Verification

Windows release DLL rebuilt. Engine 6 campaign 480/480 checks in headless and OpenGL Compatibility (RTX 3060 Ti), prior 427/427. Direct Q terrain point/tangent matched legacy BulletField; no damage through wall. Knight Q normal 1.4-second stun and threshold-triggered immunity, prior iron expiry/no retrigger check retained. Two same-tick projectiles 1 and 3 compared with original largest_player_hit, SupportStatus remaining damage and CombatTarget rounding; full/partial support absorption, dash and imported immunity cases. Mixed knight whirl and archer hit on same tick 26, damage 7 vs 1 and 7 vs 9, verified correct source and one HP event. Intermediate fixture used incorrect expected tick 25; corrected fixture after tracing actual contacts, no production workaround. Actual native gate verifies existing shield aura activation and retains prior maps, item-deletion checks and E/handoff. AI role optimization 45/45, boss projectile contact 123/123, player shield 13/13, dash direction 67/67, crowd melee 31/31, knight mobility pass, undead stats 48/48 and soul economy pass. No manual visual approval, complete matched mixed-role traces or full active-input stress test.

## Performance

Five-second headless courtyard durable roster, 60Hz physics, no scripted player attacks or sustained shield. Prior sample from baa20d2; not controlled paired A/B.

| Units | Previous AI mean ms | Current AI mean ms | Current physics mean ms | Current AI P95/P99/max ms | AI >8.33ms |
|---:|---:|---:|---:|---:|---:|
| 1000 | 0.825 | 0.812 | 0.886 | 1.424 / 1.702 / 2.427 | 0 |
| 2000 | 1.716 | 1.686 | 1.760 | 3.280 / 3.807 / 4.847 | 0 |

Zero legacy AI ticks. 2000 P99 changed 3.771 -> 3.807, maximum 4.715 -> 4.847. Mean targets remain met; do not interpret small sample differences as causal improvements. No actual rendered 120FPS claim. Evidence engine6_evidence/engine6_lightning_damage.json.

## Remaining priorities

1. Audit ordinary progression/profile aura and troop support parity (ally aura, heal/power/shield), and remaining same-tick unit damage batching/guard rounding compared with current default. Active spell timing and visual/sound parity including Q stun and knight iron indicators, hit feedback, native rising sprites. Matched mixed-role behavior tests; active E/held shield/player input stress. No old items, relics or set powers. Exact sentry+melee mixed trace and full field/knight A/B remain untested.
2. Civilian/all current battle maps and boss combat authority; visuals, animation, HUD, sound, ordinary progression/campaign/save, real active-combat FPS and regressions.
3. Switch F5 only after full parity and manual visual verification, then old-code cleanup at a stable checkpoint. Same revised current game; one native authoritative combat owner, GDScript input/UI/campaign, zero duplicate legacy AI, provisional mean AI 2ms/1000 and 4ms/2000, actual 120 FPS target not yet verified.

Existing default F5, supported native map scope and unrelated work unchanged.
