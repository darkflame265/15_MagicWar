# Engine 6 resurrection landing, item effects and handoff checkpoint

Baseline: 5a2f5ad. Current active-game rules in AGENTS.md and ENGINE6_CURRENT_GAME_BASELINE.md remain authoritative.

## Active-path audit

BattleSpells.nearby_landing_grid checks playable bounds, occupancy (including rising units), and FormationCover.outside_ruins, including closed solid footprints. The previous native perimeter-only clearance could permit a grave deep inside a building. ResurrectionQueue advances at most 20 graves per tick and checks a soft 1500 microsecond budget after the first attempt. BattalionBattle._finish_resurrections activates at most 20 per tick. _raise_soldier applies RISE_TIME / item_resurrection_speed and the coffin item's five-second 1.3 attack-rate bonus beginning at rise completion. ItemEffects.resurrection_speed is 1.25 for two Necromancy-tag items (necklace and coffin); no reachable four-piece Necromancy bonus. Current individual ranged and skeleton melee cooldowns use item_attack_speed, not movement speed. Current active arena item selection calls _apply_item_effects, including during native combat.

Crown is a real relic, not an obsolete feature. _handle_resurrection_input invokes raise_fallen_enemies to create temporary allied units without converting the original enemy record. Relic-raised flags prevent repetition and temporary parties must not transfer as permanent legion recruits. Current forest/village -> LordGate -> courtyard -> hall -> LordDuel progression grants the first relic after the LordDuel boss; LordDuel.ready_to_leave returns false. The three currently supported native maps precede that reward. Other field-boss paths are not native-supported. Do not activate an unreachable crown fixture as ordinary gameplay or improvise in-place team conversion. Full native crown creation and transfer are deferred to the later boss/roster checkpoint. Existing legacy crown remains unchanged.

## Applied

- Import closed footprint polygons once, independently of the already imported terrain perimeter. Native landing rejects polygon interiors using cached bounds and a point-in-polygon test, then checks the existing perimeter segment clearance. Exact tangent clearance remains legal. The same helper applies to player E and grave priests, with current body-radius checks, playable bounds, 16 samples per 16px ring and four rings. No duplicate projectile terrain edges or additional per-tick roster export. Geometry configuration allowed only before the first submitted tick; reset on new map.
- Retain 20 attempts/tick and add the original soft 1500us elapsed-time limit, always permitting one attempt for forward progress. Timing is hardware dependent and can exceed the budget for one expensive attempt; not a deterministic replay guarantee. Cap rise completion at 20 per tick, currently roster order rather than a separate original insertion-order rising queue.
- Pass current resurrection item speed and coffin ownership on import and item changes; use base undead attack rate with a separate native haste expiry, not a permanent multiplied imported rate. Rise duration 0.4/1.25 = 0.32s with active two-piece set; coffin 30% faster attack cooldown for five seconds after rise, returns to original base attack rate. Same restore function for E and priest. Clear stale hit/slow state on revival. No movement-speed or damage change. Dormant transfer record receives rise/haste timing on discrete revive events.
- Hold native victory transition until player E queue finishes. Preserve living inactive rising units and their timers in legacy victory handoff rather than activating them prematurely; dead deployed allied graves still restored by existing victory rules. Native remains sole combat owner until handoff.
- No crown port yet; no old golem, troop wards, group volley, discarded card evolution or extra mechanics. Default F5 and supported-map scope unchanged.

## Verification

Windows release DLL rebuilt. Engine 6 campaign 423/423 checks in Headless and OpenGL Compatibility on RTX 3060 Ti (previous 378/378). Added deep polygon interior rejection, near-edge and tangent comparison to original BattleSpells, pre-tick-only geometry configuration, map reset, 25-grave batch limit, normal and boosted rise durations, actual ranged fire cooldown before/after five-second haste expiry, active arena item effect bridge, E followed by victory and transferred unfinished rise. Existing gate/courtyard/hall and victory recruitment tests retained. First new test had a GDScript type inference error, fixed before passing runs. AI role 45/45, boss projectile 123/123, dash direction 67/67, crowd melee 31/31, player shield area 13 checks zero failures, artifact system and reward lifecycle both passed. Legacy artifact tests are not a native crown test. No manual visual approval, heavy E burst budget timing stress test, or full replay A/B.

## Performance

Five-second headless courtyard durable roster, 60Hz physics, no scripted player attack or large E burst. Prior sample from 5a2f5ad, not a controlled paired A/B.

| Units | Prior AI mean ms | Current AI mean ms | Current physics mean ms | Current AI P95/P99/max ms | AI >8.33ms |
|---:|---:|---:|---:|---:|---:|
| 1000 | 0.853 | 0.804 | 0.875 | 1.372 / 1.787 / 2.001 | 0 |
| 2000 | 1.692 | 1.723 | 1.797 | 3.579 / 4.591 / 7.586 | 0 |

Zero duplicate legacy AI ticks. 2000 P99 rose from 4.245 to 4.591 and maximum from 4.488 to 7.586; mean remains within 4ms target. Single short measurement is not evidence of causal regression or improvement. Actual rendered FPS and active E workload remain unmeasured. Evidence engine6_evidence/engine6_raise_items.json.

## Next priorities

1. Personal shield simultaneous contacts in chronological order under low mana, preserving terrain, player body and allied-body resolution, including dash. Compare original contacts and mana consumption. Then current Q terrain impact/stun and largest same-tick player hit; active item/relic damage modifiers.
2. Remaining resurrection limitations: massive congested graves profiling, exact rise activation insertion order and imported pre-existing rise/haste state, exact polygon tolerance/collision edge cases, native rise visual parity. Crown native dynamic unit addition, relic flag and temporary transfer exclusion when later native maps/bosses actually require it.
3. Mixed-role matched AI traces, civilians/all current combat maps, bosses, audiovisual/animation, progression/items/campaign/save, real active combat load and rendered checks. Default F5 switch only after verified parity; then old-code cleanup at stable checkpoint. Final goal unchanged: same current game, one native authoritative battle owner, GDScript inputs/UI/campaign, no duplicate AI; provisional mean AI <=2ms/1000 and <=4ms/2000, actual 120FPS to verify.
