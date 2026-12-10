# Engine 6 Arcane relays and upgrade input

Baseline 3f90b91. The current campaign uses BattleWeapons follow_chain/advance_shells and _chain_target to launch one follow-up from qualifying Arcane hits. The previous native path did not launch those follow-ups. Native ricochet now searches within 760 px in the live spatial grid, excludes the originating victim, filters terrain and first body contact, and uses uniform deterministic selection without replacement. Follow-up bolts and shells respect the remaining range/collision rules and disappear if their tracked target is lost. Relay beams use their own pulse cadence and do not cascade. The original departure and arrival effects and relay beam palette use native presentation events. The random stream is deterministic but not the same sequence as the legacy GDScript RNG.

TAB now opens the shared upgrade panel before the native combat input branch consumes the key. Changing projectile type cancels scheduled native beam pulses as well as clearing visuals, matching the current weapon selection lifecycle. Native remains the combat owner.

Campaign-path audit correction: drawn destructible walls are outside the default battlefield. The normal combat RMB condition in arena._input returns after handling PlayerShield. The separate focus/stroke branch can place destructible walls only on other modes, and troop mage wards are disabled. The active personal shield and static terrain remain preserved. Any future boss-owned wall or barrier must be checked against that specific encounter rather than using the old stroke path as a specification.

Windows release DLL rebuilt. Headless 1000/2000 courtyard durable-roster samples (five seconds, no scripted player fire) averaged 0.920/1.905 ms AI, P99 1.909/4.556 ms, zero duplicate legacy ticks. The preceding recorded means were 0.959/1.945 ms. These are baseline workload samples, not a high density relay or rendered FPS test.

Remaining: enemy focus rules and remaining weapon/skill edge cases, exact mixed-role behavior, forest/village civilians, full boss authority, and active-combat audiovisual and performance comparisons. Keep F5 and the old engine available until those checks pass.

Final campaign verification: 250 checks passed in headless and OpenGL, including bolt, shell and beam relay fixtures and the actual map's TAB and weapon-swap lifecycle. AI role optimization 49/49 and boss projectile contact 123/123 passed on the relay implementation.
