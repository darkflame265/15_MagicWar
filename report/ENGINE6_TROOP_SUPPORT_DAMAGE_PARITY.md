# Engine 6 ordinary troop aura and damage batching checkpoint

Baseline d95d4f6. AGENTS.md and ENGINE6_SHIELD_AND_ITEM_REMOVAL.md remain authoritative. No retired items, relics, set powers, wards, or obsolete tactics restored.

## Active-path audit
- Arena._advance_battle applies the existing BattleUnlocks profile aura to player and BattalionBattle.apply_aura before army combat. BattleUnlocks.select is reachable from the existing G arsenal shop and saved profile, separate from deleted item catalogs. Normal campaign 1/2/3 selects weapons, not support skill casts; no obsolete support-cast input or new acquisition route added.
- BattalionBattle.apply_aura applies to deployed living allied soldiers (including rising), within 230px; SupportStatus applies shield 8 for 4s on the existing 4s pulse, heal 1 each 2.5s while in range, and power +1. Out-of-range clears power and heal credit but does not instantly erase an unexpired shield. Existing timed support power +2 has priority over aura power. Resurrection resets support state.
- SoldierFire.power and BattleMelee.attack_power add support power after ordinary rank/undead base calculation. Melee damage is immediate and consumes support on contact. BulletSimulation rounds bullet power on spawn and applies directional guard per contact. BattleWeapons._hit and BulletField.add_player_hit apply direct guard and per-contact rounding. BattalionBattle.apply_damage sums projectile, beam, shell and weapon damage per body, then calls remaining_damage once and rounds HP once. BulletField.player_loss prorates actual HP loss by player-owned contribution. Collision bodies remain present throughout the same damage batch.

## Applied
- Native resident per-unit support state. Import nonempty support status once from dormant roster; send only a single aura/pulse command each tick. Native checks range, accumulates healing credit, expires and consumes shields, adds ordinary support power to ranged/melee attacks and clears support on resurrection. Export shield capacity, remaining timers, heal credit and aura-power status once at victory boundary with existing roster. No legacy AI tick or per-tick script roster transfer. Troop support visual effects and flash presentation still need porting.
- For campaign combat, keep immediate melee and debug Hit processing separate from queued projectile/beam/shell/direct weapon damage. Per-contact guard/rounding occurs before summation. Each touched body is resolved once after all contacts and relays; sort touched indices for stable roster order, reuse arrays instead of per-contact allocations. A target killed by the batch remains collidable for all contacts in that batch. Move direct laser/flame/twin resolution after unit AI. Apply Q stun after final HP damage (including iron threshold); apply sigil against aggregated direct damage and pre-absorption shield capacity. No change to ordinary skill or troop balance.
- Damage events carry capped HP loss and prorated player-owned damage separately, used by original damage-number UI. No per-contact GDScript HP write. Existing player max-hit and personal shield behavior retained. Noncampaign core retains immediate damage.
- Full legacy contact phase order is not yet identical: arcane ray processing precedes projectile sweep in native, shell splash timing and relay candidate/visual details retain existing approximations; per-unit mixed-role trace, exact mixed ownership damage-number comparison, full ally aura visual parity and real input stress remain to verify. No claim of full game parity.

## Verification
Release DLL rebuilt. Engine 6 campaign 509/509 headless and OpenGL Compatibility (RTX 3060 Ti), previously 480. Tests compare SupportStatus range, shield pulse/absorption/expiry, 2.5s heal credit and reset, power flag and actual SoldierFire damage, legacy BulletField front-body collision snapshot, simultaneous lethal shots, combined laser/projectile support absorption and integer HP rounding, directional guard per projectile, actual arena aura forwarding to troops and support timer export at victory. Previous Q, shield, E, player damage, map and item deletion checks retained. Intermediate duplicate GDScript local pulse name corrected before final validation.
Regression: AI roles 45/45, boss projectile contact 123/123, player shield 13/13, dash 67/67, crowd melee 31/31, knight mobility pass, undead stats 48/48, inspection data 327/327, Engine4 pass, soul economy pass. No manual visual approval.

## Performance
Five-second headless courtyard durable roster, 60Hz physics, no scripted player attacks or sustained shield. Prior d95d4f6 one-run reference; not controlled paired A/B. All current samples are included, not just fastest.

| Units | Prior mean AI | Current mean AI | Physics mean | AI P95/P99/max | AI >8.33ms |
|---:|---:|---:|---:|---:|---:|
|1000|0.812|0.911|1.018|1.585/2.547/2.916|0|
|1000|0.812|0.889|0.990|1.557/2.430/4.063|0|
|2000|1.686|1.916|2.023|3.850/5.144/8.992|1|
|2000|1.686|1.817|1.926|3.731/4.756/5.684|0|
|2000|1.686|1.808|1.920|3.663/4.548/5.850|0|

All values ms. Zero legacy AI ticks. Current mean targets 2ms/1000 and 4ms/2000 remain met. All current measurements have higher means/P99 than prior sample; 2000 first run recorded one spike >8.33ms, not reproduced in two repeats. Added per-unit status/snapshot and damage aggregation may contribute; no isolated attribution without controlled paired A/B. Preserve and investigate in next active-input benchmark rather than claim an improvement. Actual rendered 120 FPS not verified. Evidence engine6_evidence/engine6_troop_damage.json.

## Next priorities
1. Matched current-vs-native mixed-role combat trace (movement, attacks, casualties, support and damage ownership, sentry/knight and ranged behavior), investigate phase/order discrepancies and repeat controlled performance comparisons. Do not restore retired tactics.
2. Active player input, held shield, Q and congested E resurrection stress under large unit counts; inspect P95/P99/max and presentation overhead.
3. Civilian/all remaining maps, boss authority, visuals/animation (Q stun, iron, rise, support effects), UI/sound, ordinary progression/campaign/save.
4. Rendered gameplay FPS and final parity/manual visual checks; switch default F5 only after verification; then clean old engine code at a stable checkpoint.

No items, relics or sets to migrate. Same revised current game, one authoritative native combat owner, GDScript input/UI/campaign, zero duplicate legacy AI. F5 default and supported native maps unchanged. Preserve unrelated user changes.
