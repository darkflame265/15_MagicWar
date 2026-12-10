# Engine 6 live Arcane lock, retarget, relay and echo presentation checkpoint

Baseline: 43dbc5b. Current-game migration rules in AGENTS.md, ENGINE6_CURRENT_GAME_BASELINE.md and ENGINE6_SKILL_FEEDBACK_PARITY.md remain authoritative.

## Current-path audit and corrections

The reachable TAB upgrade path uses ArcaneVolley projectile rank/type, automatic tracking, ricochet and sigil. The old BattleGrowth card evolutions are still dormant and were not activated or newly ported. No new combat mechanic or balance change is intended.

- Acquisition: arena._arcane_lock_candidates and ArcaneTargeting.pick use current visibility, the player's 1000 px acquisition radius, target attack radius (distance to its edge), then nearest center. The native snapshot now supplies one ID/position/radius at cast and beam charge time, using the same selection criteria. All portals in a release use that chosen ID; if it is lost before processing, fall back to the cursor. Native remains the authoritative damage/AI owner. Original charging direction, launch direction and 0.18 s tracking marker now use native target data. The marker reads only one stable unit ID (constant-time for normal consecutive campaign IDs), not a GDScript roster export. The host selection scans the published snapshot only when requested, not each frame or for each projectile.
- Retarget: arena._retarget_arcane_bolts reacquires once from current view and player range, with remaining travel as a separate constraint. Pass the current view rectangle each native combat tick. Native retarget queries the local 1000 px player area, filters by the current view and projectile's remaining travel. If no explicit live-view command has been supplied (isolated host fixtures), use the cast view. Once a primary projectile loses a target, its single retarget opportunity is consumed; relay target loss still removes the projectile.
- Lifetime: primary guided projectiles use the map-sized BattleWeapons.volley_lifetime budget, not the short ArcaneTargeting.guided_lifetime reserved for follow-up bolts. When no lock is obtained, use unguided lifetime. Clip native campaign projectile travel to the final fractional tick and use current battle.field.grow(180) bounds. Moving shield sweep scales by the actual bullet duration. Noncampaign bounds preserved.
- Relay: current trace_arcane_beam reports a front shield contact as an enemy body when reduction is below 100%; native previously suppressed relay on this valid contact. Keep original frontal damage reduction and one relay per original ray; allow chain on that contact. Primary shell/relay bullet impact point now uses body surface for unguarded contact, swept point for frontal guard, matching legacy BulletSimulation. Existing relay eligibility, source exclusion, terrain screening, nonrecursive behavior and 760 px limit retained.
- Presentation: native relay bolts emit flight segment events to existing ChainFx 128-entry trail ring (not shell/beam relay trails). Final shell sends a visual-only .18 s echo warning to original ArcaneShell draw code; separate from legacy damage echo array, expired/reset independently, cleared when native owner stops. No second damage simulation and no newly created artwork.

## Verification

Windows release DLL rebuilt. Engine 6 campaign 337/337 checks in headless and OpenGL Compatibility on RTX 3060 Ti (previous 309/309). Added live-camera target replacement, acquisition radius-edge comparison with ArcaneTargeting.pick, 1000 px player range, guided lifetime after losing nearby target, final fractional travel, guarded beam relay, native-only echo preview, relay trail geometry/type. Existing real gate/courtyard/hall integration, victory/handoff, weapon/skill and inactive feature tests remain. AI role optimization 45/45, boss projectile contact 123/123, player shield area 13 checks with zero failures, player dash direction 67/67, crowd melee 31/31. No manual visual approval or full prototype suite run. Same native game owner, old F5 and boss fallback unchanged.

## Performance

Five-second headless courtyard durable roster at 60 Hz physics, no scripted active player fire. Prior values from 43dbc5b report, current measured samples not a controlled paired A/B.

| Units | Previous mean AI ms | Current mean AI ms | Current physics mean ms | Current AI P95/P99/max ms | AI >8.33ms |
|---:|---:|---:|---:|---:|---:|
| 1000 | 0.775 | 0.843 | 0.914 | 1.716 / 2.006 / 2.253 | 0 |
| 2000 | 1.684 | 1.714 | 1.787 | 3.487 / 3.744 / 4.737 | 0 |

Zero duplicate legacy AI ticks in both current samples. 2000 P99 fell from 4.662 to 3.744 ms, maximum from 6.073 to 4.737; mean rose slightly. 1000 mean/P99 rose (previous P99 1.621). Still below provisional 2/4 ms AI mean targets. This does not measure active guided volleys or rendered FPS. Evidence engine6_evidence/engine6_arcane_live_lock.json.

## Remaining limitations and next priorities

- Arcane: exact same-tick legacy batched damage ordering vs immediate native damage (including target death/relay selection), exact random stream, low-HP edge cases, full active combat load and visual comparisons, beam wall/guard impact details, and current item/relic effects remain. Selection uses published native snapshot, not a second live roster; rare same-tick target death can cause fallback. Echo warning is presentation-only and may differ from native time by a tick. Do not claim complete weapon parity from these fixtures.
- Next checkpoint: active F blink and Shift dash, particularly target aim invalidation and projectile intangibility. Existing legacy BulletSimulation permits enemy shots to pass through the player during dash (including fractional protected time); native hurt_player currently suppresses damage but can consume the projectile. Audit actual active input and protected-time semantics before patching. Also E full solid-footprint landing and item/relic behavior, shield simultaneous chronological contacts and Q terrain feedback.
- Then current mixed-role AI comparison, civilians/all combat maps, bosses, audiovisual/animation, items/progression/campaign/save, real active-combat load and rendered validation, default F5 switch only after approval, old-code cleanup after checkpoint. Preserve all existing user changes, current game behavior and the explicit excluded-feature list.

Final goal: same current MagicWar gameplay and balance, C++ single authoritative combat owner, GDScript inputs/UI/campaign, no duplicate AI, 1000 <=2 ms and 2000 <=4 ms mean AI provisional targets, 120 FPS actual gameplay target to verify.
