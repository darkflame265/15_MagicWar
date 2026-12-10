# Engine 6 player skills / shield feedback checkpoint

Baseline: 23375be (Codex's last relay/upgrade checkpoint). Current-game rules in AGENTS.md and ENGINE6_CURRENT_GAME_BASELINE.md remain authoritative.

## Active-path audit and priority correction

The preceding handoff proposed Focused Barrage as the next feature. This was incorrect: the conditional reader in arena._advance_battle_weapons and BattleWeapons.apply_volley_focus are still present, but BattleGrowth.evolution starts at -1 and no current gameplay code calls BattleGrowth.offer/choose or assigns its evolution. The reachable TAB upgrade menu uses ArcaneVolley rank/projectile/tracking/ricochet and related current unlocks, not the old BattleGrowth card flow. Only prototype tests explicitly select Focused Barrage/Twin Beams and the other card evolutions. Do not activate or newly port Focused Barrage. Retain already-present guarded dormant implementations for later cleanup; do not treat old card evolutions as required active functionality. The current guided bolt, beam, shell, sigil and relay paths remain active and unchanged in this checkpoint. The earlier obsolete group volley, troop ward, fixed guard formation, dodge, golem and separate shield-bypass exclusions still apply.

## Applied

- E resurrection: use a native reserved-grave bitset for the staged queue; reject duplicate pending/running requests; release any grave-priest patient reservation before native planning. Up to 20 graves per tick, include earlier rising bodies in occupancy. Send a single completion event reporting accepted landings; the shared arena returns E cooldown if none succeed and clears lightning aiming on accepted cast. Grave-priest revival now identifies its caster instead of being mistaken for player E.
- Match current BattleSpells.nearby_landing_grid clamp, bounds, 16 samples x four 16 px rings, body radius sum and terrain clearance max(18,radius) for shared native landing. Existing native line-segment terrain representation cannot yet guarantee exclusion from the deep interior of solid polygons. Exact tangent handling may differ. The native deterministic 20-per-tick cap does not yet reproduce the original additional 1500 us budget. Crown recruitment, resurrection-speed/haste items and original support reservations still require further comparison.
- Q: send actual native field contact points (maximum 12 FX contacts, all in-range targets still receive the existing stun logic) and projectile hit point/axis to original LightningFx. Field cast retains existing GDScript cooldown and range handling. No additional damage or stun changes. Lightning terrain-contact feedback and precise legacy stun/iron-will semantics still need comparison.
- RMB shield: use actual swept contact point, interpolated shield center and outward direction rather than a guessed player movement direction. Interior purge uses projectile world position; boundary hit uses original shield radius. Reuse PlayerShield ripple/purge, guard particle and shared audio. Round projectile power before existing 1-3 mana cost, matching legacy spawn. Failed absorption does not emit contact; no new defensive ability or balance change. Native still resolves collisions in bullet iteration order; compare simultaneous contacts with low mana against legacy chronological sort. Shield impact item/reflect effects and all edge cases remain pending.
- F5 default, boss fallback, old engine, existing art and unrelated changes preserved. No duplicate combat state owner introduced.

## Verification

Windows release DLL rebuilt. Engine 6 campaign 309/309 in headless and OpenGL Compatibility (RTX 3060 Ti); prior checkpoint report recorded 250/250. Added 25-grave two-tick completion, duplicate cast rejection, no-landings event, retry after failure, edge landing compared to current BattleSpells helper, Q field and bolt events, actual-map lightning FX bridge, shield boundary and interior event, insufficient mana. Existing gate/courtyard/hall, obsolete feature absence, native victory/handoff tests retained. AI role optimization 45/45 on the actual invocation, boss projectile contact 123/123, player shield area 13 checks/zero failures, player dash direction 67/67, crowd melee 31/31. No screenshot or subjective visual approval, no rerun of all historical suites. Current source and test fixtures reviewed; not a full behavior-equivalence claim.

## Performance

5 second headless courtyard durable roster (60 Hz physics, no scripted player attacks or skill bursts). Prior values from 23375be report, not controlled paired runs.

| Units | Prior AI mean | Current AI mean | Current physics mean | Current AI P95/P99/max | AI >8.33ms |
|---:|---:|---:|---:|---:|---:|
| 1000 | 0.920 | 0.775 | 0.832 | 1.402 / 1.621 / 1.698 | 0 |
| 2000 | 1.905 | 1.684 | 1.747 | 3.297 / 4.662 / 6.073 | 0 |

All values ms; zero duplicate legacy AI ticks in both runs. P99 for 2000 increased from 4.556 to 4.662. Lower observed means do not establish a causal speedup, rendered FPS or peak skill-heavy performance. Evidence: engine6_evidence/engine6_skill_feedback.json.

## Next priorities (revised from handoff)

1. Active arcane targeting parity: current view/remaining lifetime on retarget, guided lock and echo/relay timing/telegraph; no dormant BattleGrowth card revival.
2. Finish active player skill parity: E solid footprint exclusion, time budget and actual item/relic rules; F blink and Shift protection/aim cancellation; shield simultaneous contact order, item and hit feedback; Q terrain and exact stun comparisons. Compare actual unlocked options and item effects. Do not invent mechanics.
3. Matched mixed-role AI comparisons (guard/protection, pursuit replacement, mobile/retreat fire, skeleton and giant, knight, sentry, priest).
4. Current civilian battle maps and boss authority, then full audiovisual parity and progression/items/saves integration.
5. Full active-combat performance and regression validation, then F5 default switch and obsolete code cleanup after checkpoint. Same existing game, one native authoritative combat owner, GDScript UI/campaign retained; 1000 <=2 ms, 2000 <=4 ms average AI provisional targets, actual 120 FPS target to be tested.
