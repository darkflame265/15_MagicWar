# Engine 6 campaign pursuit membership and shield approach

## Scope and reference

Baseline commit `7d4dcd5`. The default `BattalionBattle` step calls `PursuitDetachment.sync_individual` when pursuit is enabled and the player is alive. It fills the four role quotas from half the enemy roster and keeps at least 10 shield troops, 12 archers, two mages and two clerics in the main force when available. The legacy `sync` group path was excluded. Active individual guard planning uses a separate 200 px approach goal for assigned shields. Assigned units use a 238 px/s movement speed.

Engine 6 previously filled only the archer and mage quotas. This change uses the current four-role selection and exposes all four through the native snapshot. Assigned shields face the player, use the existing individual pursuit goal and speed, and no longer count toward the main frontline. Existing collision and obstacle routing still apply. Cleric pursuit-specific escort movement and treatment prioritization need separate comparison. No additional discarded tactic was found in this slice, and none was reactivated.

## Verification

- Built the Windows release GDExtension again.
- The mixed 40-enemy fixture invokes the current GDScript pursuit selector and compares each member against the same native roster. The old DLL fails this assertion. The new DLL passes, including clearing the detachment.
- Engine 6 campaign checks 192/192, including gate, courtyard, hall, and inactive obsolete behavior. Role optimization checks 49/49.
- The matched roster fixture establishes initial membership. Casualty replacements, same-count changes, scheduling differences, ordinary shield cover positioning, and lone-player chase require further parity tests.

Legacy campaign path parity passed 2,674 duel and 5,268 courtyard comparisons. The two Engine 5 F10 assertions fail identically in a clean 7d4dcd5 checkout and after this change.

## Headless court benchmark

Five measured seconds, durable roster, native Engine 6 before and after. These measurements include the changed AI workload and do not establish display FPS or a repeatable speedup.

| Units | Before AI mean / P95 / P99 (ms) | After AI mean / P95 / P99 (ms) |
| --- | --- | --- |
| 1,000 | 1.523 / 2.701 / 3.475 | 1.319 / 2.156 / 3.031 |
| 2,000 | 2.617 / 4.510 / 5.075 | 2.509 / 4.538 / 4.993 |

All four runs had zero duplicate legacy AI ticks. The 2,000-unit maximum was 8.099 ms before and 6.857 ms after. See `engine6_evidence/engine6_pursuit_parity.json`.

## Next priorities

Finish individual shield cover positioning and facing (1-1), then pursuit replacement timing, pursuit cleric support/escort, and lone-player chase (1-2). Compare individual fire and moving retreat fire (1-3), skeleton and giant melee (1-4), knights (1-5), sentries (1-6), and healing/revival (1-7), followed by role parity (1-8). Remaining migration work is player combat, maps and bosses, presentation, progression and saves, then matched validation before switching F5 and removing the legacy combat engine.
