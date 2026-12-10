# Engine 6 troop presentation and combat feedback checkpoint

Baseline 8183567. Scope: restore active presentation omissions discovered in Engine 6 native host; preserve current gameplay, attacks, cooldowns, hit/raise timings, stats, AI, normal campaign route and rollback. No retired aura, items, relics, tactics, new unit art, or paid resources. Read art/style_guide.md and art/unit_proportion_guide.md; reuse approved existing art, not new atlas.

## Applied
- Native host previously hid every dead or inactive body immediately. Snapshot carries existing rise deadline and E reservation state; renderer now distinguishes live, .44s falling, eligible allied undead grave, .4s rising and hidden. Uses existing skeleton grave atlas cell, skeleton three rise cells, existing giant idle art with vertical expansion, directional troop idle art revealed upward. Death collapse/fade is a lightweight presentation approximation using existing role sprites, not a new frame atlas or exact recreation of every old particle effect. Enemy bodies fall then disappear; allied graves only after real death. Reserved graves hidden and living ring restored only on activation. Draw graves behind living sprites. Suppress duplicate legacy grave underlay while native host owns presentation.
- Restore original green continuous and red split team rings using the same TroopRingBatch textures/quad, two retained native MultiMesh batches, native interpolated positions and role foot offsets. Upload each team's buffer only when transform data changes; update visible count only when count changes. No per-unit GDScript drawing or extra AI loop. Exclude travelers and boss proxies from this batch; their specialist presentation remains.
- Carry stun state to normal pose kernel; correct mage windup duration, keep knight attack/recovery brace, include hit displacement for knight/giant, existing iron-will tint. Show a bounded two-line healing connection only when the living human cleric is actually in its treatment state (not reconnecting). Restore one iron-will event and existing sound on native activation, with duel's original mirrored sound retained, no duplicate.
- Native damage event keeps exact lost HP and player-owned share at existing indices; append actual direction and guard flag. Dispatch visible troop hit/guard effects through existing CombatEffects pool, cap additional troop impact emission at 12 per physics tick. Keep player damage numbers policy and existing player shield/hurt sounds; rate-limit player attack confirmation and ordinary ambient hit sound. Guard sparks do not reuse the player's barrier sound. No new combat damage is calculated by feedback.
- Low HP: one subdued synthetic resonance on entering <=20% in combat, rearm above 25% or reset/death. No heartbeat loop, repeated flashes, screen shake or fake HP. Uses existing tone synthesis and normal ~60Hz HUD cadence. Not manually listened to; sound quality needs user playtest.
- Retain damage-number draw commands when empty; redraw during active entries and once after expiry. Preserve merge, text capacity, incoming priority and exact loss. No new spam of army/heal numbers. Original boss projectile owner/AI adapter remains.

## Verification
Three release DLL builds pass; final DLL tracked. 104 visual feedback assertions including actual native phase state, exact damage/guard metadata, ring population across death/grave/rise, unchanged buffer reuse and one iron-will event; 515 campaign, 42 route, 21 special, 74 common HUD, 16 health, 114 hover, 123 boss projectile: 1009 counted assertions pass. Combat audio cooldown/hysteresis and damage number tests separately pass. First fixture expected synthetic Hit command to be unowned, corrected expected player-owned share to match existing source 0 semantics, no gameplay change. No new errors in final checks beyond established shutdown warnings: 7 dummy texture RIDs, 46 resources, 617/628/498 ObjectDB in relevant tests. Same counts as earlier corresponding tests; no claim leak fixed.

### Rendered profile
One GL Compatibility Godot process, RTX 3060 Ti / i5-12400F, 1920x1080, uncapped and VSync off, two real hall runs with durable 77-unit roster and player HP 10000. 2s warmup + 5s measurement; native combat, no duplicated legacy AI. Active variant adds eight fixture-only lethal commands, E, Q, shield and 24 requested player projectile commands (diagnostic, not real balance/normal player input). Roster/attack workload differs. No old/new controlled baseline or boss remeasurement. Historical 803.62 FPS cached redesigned hall not directly comparable.

| Variant | Average FPS | Mean frame ms | P99 ms | Max ms | Min units | Peak bullets |
|---|---:|---:|---:|---:|---:|---:|
| Ordinary | 894.81 | 1.11756 | 1.944 | 3.639 | 77 | 13 |
| Active | 778.39 | 1.28471 | 2.332 | 4.796 | 69 | 17 |

All eight killed fixture allies restored. Native presentation CPU 0.02560/0.02705 ms per display frame. Main costs still render-server CPU 0.60564/0.67304, GPU 0.50607/0.54382, world draw 0.20742/0.24573. Active damage text 0.02892ms/frame vs no samples when empty, inclusive physics 0.00974/0.01124ms per frame (0.14477/0.14578ms per tick). Scopes overlap; cannot add. Ring uploads often both teams each moving frame due to true interpolation, two batches not per-unit draw. No guarantee of FPS across different loads.
After timing captured actual rendered live/fall/grave/rise/restored for IDs 16,55,69. Visual phase [1,2,3,4,1] for each; live rings 77/74/74/74/77. Reviewed contact sheet of actual cropped JPEGs. Existing dense overlap, tiny units and large synthetic damage numbers are visible; no full manual visual approval, 4K check or individual knight/sentry pose/audio quality review. No new body sprite frames produced. Full screenshot and details saved under performance_reports/visual_restore_visual/ (local, not committed as assets).

### Headless active load
Existing engine6_active_combat_stress.gd, real courtyard geometry and 360 scripted ticks at 60Hz with 40 fixture graves, E, Q, RMB and 40 requested projectile shots. Native present called once per tick with dummy rendering server; not GPU FPS. Both restore allies, zero legacy AI ticks.

| Units | Physics mean | P99 | Max | Native present mean | Present max | Peak bullets |
|---:|---:|---:|---:|---:|---:|---:|
| 1000 | .7390ms | 1.520 | 2.032 | .1648ms | .666 | 332 |
| 2000 | 1.5175ms | 3.636 | 4.569 | .3241ms | 1.227 | 581 |

## Remaining priorities
1. Normal-HP actual player playtest, check movement and attack/hit/grave/rise quality, low-health and impact sound mix, dense rings, boss specialist presentation. Remaining exact knight blade swing/thrust telegraphs, sentry distinct art and older specialist effect differences need separate assessment, no unapproved asset changes. This task did not replace the old art or finish all bespoke combat animations.
2. Overall scenario stability and measured lifecycle/resource leak investigation; retain baseline exit warnings and compare repeated map/duel loops before cleanup.
3. Rendered 200/500/1000/2000 and 5000 if supported, active workload and both boss phases with fixed trace, then optimize measured rendering/bridge bottlenecks. Final old engine cleanup only after verified parity.
