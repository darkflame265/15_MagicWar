# Engine 6 individual shield facing parity

Baseline 00930c6. The default individual plan uses BulletField.incoming_direction during shield plan review, then prefers that facing when the summed direction has squared length at least 1.5. The projected contacts use up to 0.6 seconds of remaining projectile travel, a 25 px contact circle, and distances above 100 px and at most 600 px. When this doesn't trigger, the shield faces its combat target. The guard's protection target and movement target are separate decisions.

Engine 6 used only target direction. It now accumulates the same projected threats at its existing guard plan cadence. Each projectile visits the existing spatial grid along its projected corridor, then the shared swept-circle test decides whether it contributes. Local shield spacing also uses the neighbor's previous position as in the default campaign. No fixed formation, ward, dodge, or alternate tactic was enabled.

The comparison fixture uses the existing BulletSimulation as the reference. A single side projectile keeps the guard facing its combat target. Two matching side projectiles make it face the incoming fire. The old DLL fails the second check and the rebuilt release DLL passes it. Engine 6 campaign 195/195, AI role optimization 49/49, boss projectile contact 123/123.

Five-second headless courtyard runs with durable rosters. Values are ms for AI processing.

| Units | Before mean / P99 | After mean / P99 |
| --- | --- | --- |
| 1000 | 1.256 / 2.554 | 1.307 / 3.190 |
| 2000 | 2.511 / 5.329 | 2.431 / 5.700 |

Both means remain inside the project targets. P99 rose in both samples. No sampled AI tick exceeded 8.33 ms and no legacy AI ticks were reported. This is one run per condition and no in-game rendering FPS was measured.

The shield planner still needs matched validation of protected-ally selection, obstacle routing, and facing cadence. Next are pursuit cleric escort and treatment, casualty replacement, lone-player chase, then independent mobile fire and retreat fire. The default engine switch remains pending complete combat and presentation parity.
