# Engine 6 default campaign specialist rollout

Baseline a6125b0. All seven normal F5 maps now select Engine 6. Forest, entrance and village A preserve authored civilian decision logic in a bounded adapter: civilian pose and contact intents enter the native common combat world; HP, stun, projectile contacts and normal soldier AI are native. Native victory exports once, then the existing E recruitment workflow continues. Ordinary ally combat begins rather than following the player during the active encounter. Civilians retain their authored script drawing.

Lord duel uses a boss target proxy in the Engine 6 army director. Native army movement, combat decisions, melee, healing and resurrection operate without BattalionBattle.advance after import. Ranged shots enter the existing single boss-aware C++ BulletSimulation; the authored boss script retains defense, patterns, HP, awakening, phase changes and damage rules. Bounded per-tick specialist mirrors reconcile resolved projectile damage and status; normal large battles do not use these mirrors. Staged pre-import deployment and post-clear behavior remain separate. Native army projectile count stays zero in the duel; there is no parallel projectile simulation. --legacy-campaign remains available. Old debug fixtures and old FieldBoss paths are not all migrated.

## Verified
- Release DLL rebuilt.
- Default F5 route: 42/42, six stage clear/recruitment transitions, 77 allies enter duel. Boss HP 600 -> 591 from real army attacks; 121 native ticks, 25 shots, 0 legacy AI ticks.
- Campaign regression: 515/515.
- Specialist encounters: 21/21 on three successful runs. Forest actual melee and laser, lightning stun. Duel controlled grave resurrection, actual boss-aware projectile awakening, second phase, defeat and one-time reward; 352 native ticks, last run 90 ranged shots, 68 melee hits, zero legacy AI ticks. Forced kills, high HP and isolated grave conditions are test fixtures, not normal play balance.
- Boss projectile contact: 123/123.
- Civilian melee: three pre-existing failures reproduced with original melee handler. Updated test-only target HP to 10 to survive recovery checks, and expected rounded damage 2 instead of 1.5; all 29 checks pass. Production stats unchanged.
- 360-tick active stress: 1000 units mean/max physics 0.758/2.359 ms, 2000 units 1.619/5.819 ms, P99 1.827/4.690 ms. Both raise 40 graves and execute repeated shots, with zero legacy AI ticks. Headless CPU timing only; not GPU FPS or exact comparable benchmark.

## Remaining
Actual rendered visual/audio/UI and GPU FPS validation, native grave/rise presentation, resource cleanup warnings on test exit, full unassisted balance and boss pattern playthrough. No claim that all specialist code is C++ or that exact original timing/path parity is proven. Keep rollback and old implementation until visual and regression validation. Existing unrelated import/UID/translation changes excluded from commit.
