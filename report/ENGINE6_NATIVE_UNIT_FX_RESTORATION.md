# Engine 6 native troop visual restoration
2026-12-12. User observed missing overhead cooldown rings and wrong cleric beam color. Local changes on top of uncommitted native Hall and common immediate entry work. Existing unrelated art imports and lord mage presentation edit preserved. No preference, balance or engine-selection change.

## Root cause
Native host previously rendered treatment as two green lines at center offsets; no overhead cleric/priest timer, priest cast particles, painted mage charge geometry, heal completion burst, iron status icon or stun/slow marks in the live troop overlay. The existing GDScript TroopPose/ResurrectionFx/KnightPose/LightningFx paths still have the authored effects. Existing ward/aura features intentionally disabled; do not restore them.

## Applied
- Common native campaign_unit_fx.hpp consumes the native published snapshot and the same atlas pose transform as the rendered body. Real patient slot is carried in snapshot, with reconnect state; target uses interpolated previous/current coordinates. No per-frame patient scan, no second battle owner or GDScript combat fallback.
- Human cleric gold #ffdd8e beam, staff gem socket, 6px translucent line / 1.6px core, recipient ring, five flowing motes, gold #ffdf91 cooldown ring using actual 3s timer, ready flash and staff glow. Cleric HP bar returned below body to avoid overlap with status ring. Undead priest uses jade #93f5cd lantern socket, 0.58 release pose transition, flying particles and grave ring, real 6s cooldown. Beam removed during reconnect; no beam for undead.
- Mage painted socket and violet charge/release effects; heal completion timestamp and gold burst; knight iron-will status shield/timer; original stun and slow marks. Simulation damage/heal rates/cooldowns unchanged. New visual fields are derived or presentation-only, no gameplay checksum contribution. No return of retired troop wards, group volley or passive aura.
- Single-job C++ DLL compiled twice successfully; Engine6Campaign requires campaign_support_visual ABI. Integrated gate now requires real rendered unit FX checks before performance acceptance, not headless-only. Old DLL fails closed rather than silently losing visual effects.

## Verified
- Native FX headless27/27, actual rendered36/36: real support state, no pre-windup beam, gold midspan pixels with no previous green midspan, both overhead ring palettes, completion/expiry, mage charge, render checksum unchanged. Five actual isolated fixture PNGs copied to report/engine6_evidence/unit_fx_captures. Targeted palette checks, not exhaustive exact pixel parity with old renderer.
- Native campaign656/656, existing special visual13/13, common entry218/218, strict route129/129 repeated after new ABI guard, all seven native owners, Python gate parser8/8 including actual rendered marker. Full rendered fixture1385/1385, eight samples.
- Hall long fixture68/68 (60 seconds, durable stationary player, no forced kills), all62 reserves released at tick587 (~9.78s), pending0/carried0. At 20s allied army defeated; 15 enemies remain and no natural clear. This validates release not balance or natural victory.

## Fresh rendered performance (descriptive, not matched A/B)
RTX3060Ti, 2560x1440 GL Compatibility uncapped VSync off. Prior common-entry baseline still has five workload mismatches; entrance mean +9.2% and P99 +17.6%, gate P99 +11.9%, village P99 +19.8%. Integrated comparison failed nine issues. No baseline redefinition, no rollback of restored visuals to pass FPS.
| Map | FPS | Render CPU ms/frame | Render GPU ms/frame | Native presentation ms/frame |
|---|---:|---:|---:|---:|
| forest | 643.26 | 0.7227 | 0.5362 | 0.0080 |
| entrance | 791.73 | 0.6615 | 0.5349 | 0.0120 |
| village | 655.98 | 0.7449 | 0.5242 | 0.0117 |
| gate | 823.69 | 0.6355 | 0.5143 | 0.0365 |
| courtyard | 666.62 | 0.8055 | 0.5051 | 0.1356 |
| hall | 641.58 | 0.8870 | 0.5203 | 0.1585 |
| boss1 | 605.14 | 0.8309 | 0.5203 | 0.1382 |
| boss2 | 636.07 | 0.7545 | 0.5397 | 0.0886 |

## Remaining work / limits
1. P0 visual parity audit beyond user examples: giant skeleton sweep/walk/recovery, knight iron ground/afterimages, undead rise/death dust, mage underlay aura (visual only, not retired gameplay aura), and full health/status presentation. These have not been fully restored or pixel-compared in this step. Iron/status marks implemented but dedicated fixture pixel verification still pending. Preserve authored art/animations, no fake effects or retired systems.
2. P1 native FX/render-server submission measured same-state candidate vs reference, especially Hall .1585ms and courtyard .1356ms presentation per frame, boss1 .1382ms. Retain commands keyed by actual clock/visible phase and transforms only if exact output proved; do not remove effects or lower quality. Common render CPU dominates .6355-.8870ms/frame. Village prop prep .1400ms/frame merits further evidence. Nested CPU/GPU scopes overlap; not additive.
3. P1 boss projectile and presentation, village props, forest tail variance; P2 matched fixed replay and all-map800 FPS target. Natural player-controlled Hall clear not verified.
4. No Git commit/push or export: integrated historical performance gate still fails. Local source and new DLL are applied. The integrated gate visual addition is separately unit-tested and verified against the real rendered marker; the earlier full run used the same binary before the gate runner addition.

Native DLL SHA256: 25c08b3c31202c48c77df76bebab0b7d56db8ae0ecd84d7f800d50227a79f2ed
Evidence: report/engine6_evidence/engine6_unit_fx_rendered_profile.json, report/engine6_evidence/unit_fx_captures; raw performance_reports/quiet/unit_fx_*.log.
