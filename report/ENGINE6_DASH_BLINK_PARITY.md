# Engine 6 dash and blink parity checkpoint

Baseline: d163ae9. Current-game migration rules in AGENTS.md, ENGINE6_CURRENT_GAME_BASELINE.md, ENGINE6_SKILL_FEEDBACK_PARITY.md and ENGINE6_ARCANE_LIVE_LOCK_PARITY.md remain authoritative.

## Active path audit

FlightDash.consume supplies the duration actually spent dashing in each physics tick; arena._move_player reduces protected_time if terrain stops the dash. Current BulletSimulation.advance ignores only player body contact during that duration, checks the unprotected tail of a partial tick, and still resolves other units, terrain and shields. Arena._hurt_player separately ignores HP damage if any dash protection remains in that tick. Therefore a tail contact can consume a bullet without damage; it is not a new vulnerability rule. Ordinary post-hit invulnerability and the durable benchmark flag are separate from projectile intangibility.

Current F uses arena._try_blink and BattleSpells.blink_landing with a skill-time occupancy snapshot, cancels the player's own dash, sets player velocity and old_player to the landing, retains existing cooldown and camera handling. BattalionBattle.invalidate_player_aim clears old group/pursuit/rear response plans and returns sentries from Pursue or Aim (not active Dash). The active SoldierFire.advance_mobile recomputes the current ray, while SkeletonInfantry and BattleKnight resolve their committed attack with current target/geometry. The old native blanket cancellation of player-targeted individual fire, melee swing and knight thrust was too broad. Do not revive disabled group aim behavior.

## Applied

- Pass exact FlightDash.protected_time to C++ independently from the durable benchmark HP-protection flag. Keep the existing three-argument host API compatible via an optional dash_time argument. Native clamps to DT and resets dash time at each tick. Only the player body contact is skipped during the protected segment, including the final fractional tick. The unprotected tail uses the same swept circle algebra as legacy. Other collision candidates remain intact; equal contact fraction prefers player body zero, matching the original mixed-body order. Keep current whole-tick HP immunity if protected_time > 0 and existing 0.5 s post-hit immunity; no new balance rules.
- Native blink resets both position and previous position to landing, retaining existing sentry Pursue/Aim return. Remove broad individual ranged/melee/knight windup cancellation; valid individual mobile fire updates aim on the next tick without treating teleport distance as velocity. Attack range/cone and normal cancellation checks still apply. Already emitted projectiles remain in flight. Shared movement, direction preference, cooldown, landing and camera code unchanged.
- Use native player damage event to restore the original player hit-number anchor and 0.5 s blinking presentation timer. Native still owns HP and immunity; no second damage application. Hash includes dash time, protection flag and immunity state.
- Preserve all excluded mechanics, old default F5 and boss fallback. No user art/metadata changes.

## Verification

Windows release DLL rebuilt. Engine 6 campaign 378/378 checks in headless and OpenGL Compatibility on RTX 3060 Ti (prior 337/337). New direct comparison of six projectile cases against original BulletSimulation: full dash, partial tail contact, ordinary contact, shield during dash, durable HP protection, contact ending before the unprotected tail. Check that a passed projectile can damage an ally behind the player, shield mana is still spent, partial tick HP suppression remains, and mobile aim retains its deadline through blink. Sentry returns, distant committed melee misses without forced cancellation. The old test asserting blanket melee cancellation was replaced with the current rule; its fixture was moved earlier in the windup so it actually observes the retained state. One initial test script argument-count error and one incorrectly timed test assertion fixed before final passing runs. Existing real gate/courtyard/hall integration, victory/handoff and inactive feature tests retained. AI role optimization 45/45, boss projectile contact 123/123, player shield area 13 checks zero failures, player dash direction 67/67, crowd melee 31/31. No manual visual approval, full prototype suite, full knight blink A/B, or rendered gameplay FPS measurement.

## Performance

Five-second headless courtyard durable roster at 60 Hz physics without active player input. Prior data from d163ae9; not a controlled paired A/B.

| Units | Previous AI mean ms | Current AI mean ms | Current physics mean ms | Current AI P95/P99/max ms | AI >8.33ms |
|---:|---:|---:|---:|---:|---:|
| 1000 | 0.843 | 0.853 | 0.934 | 1.683 / 2.070 / 2.168 | 0 |
| 2000 | 1.714 | 1.692 | 1.765 | 3.649 / 4.245 / 4.488 | 0 |

Zero legacy AI ticks in both current runs. Current 2000 P99 increased from 3.744 to 4.245 while maximum fell from 4.737 to 4.488. Both mean targets remain met. These small changes do not establish a causal performance improvement. Evidence engine6_evidence/engine6_dash_blink.json.

## Remaining limitations and next priorities

- Next: E resurrection solid footprint exclusion and original time budget, actual active resurrection speed/haste and crown relic rules. Then personal shield simultaneous contacts sorted chronologically when mana is scarce, Q terrain impact/stun and item/relic effects. Audit active paths before porting; no old golem, card evolutions or troop wards.
- Player damage is still applied immediately in native rather than selecting the largest same-tick hit as legacy arena does; current damage feedback still lacks some exact hit direction/particles. Player support/item reduction and last stand must be audited and matched separately. Dash protection was not used to change those rules. Blink attack handling has targeted fixtures, not comprehensive matched AI traces. Retain shared F landing/camera rules and verify visually on supported maps.
- Follow with current mixed-role AI comparisons, civilian and all combat maps, bosses, audiovisual/animation, progression/items/save, actual active-combat load and rendered validation. Switch F5 only after parity and visual verification, then old-code cleanup after checkpoint. Existing game functionality and balance unchanged by design; one native authoritative combat owner, GDScript UI/input/campaign, no duplicate AI, provisional mean AI targets 2 ms/1000 and 4 ms/2000, actual 120 FPS target not yet verified.
