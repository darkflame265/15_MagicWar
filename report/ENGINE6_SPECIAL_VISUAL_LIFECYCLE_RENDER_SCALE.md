# Engine 6 special presentation, lifetime and scale checkpoint

Base e93580b. Preserve authored combat, all seven default maps, retired-content decisions and rollback. No new art or balancing.

## Implemented
- Knight sword from existing glove sockets, whirl windup/sweep, thrust lock and wall-clipped preview, dash streak; sentry windup endpoint and dash. Snapshot metadata is read-only presentation; damage and action timing remain authoritative. Existing sentry sprite substitute retained. Headless visual/attack checks verify thrust damage 10, sentry damage 4 and culling invariance. No manual sound or special-art approval.
- LordMage's legion reference changed to WeakRef; the battle already owns the boss. Invalidate previous stage HUD/snapshot references on reset and activation via one shared method. Old BulletField reuse intentionally distinguished from leaked ownership. Three repeated courtyard/hall/duel cycles with restarts: before 3354 leaked objects, 7 RID, 46 resource warnings; after 33/33 checks, no shutdown leak warnings in that fixture. Object count at repeated duel restart 5371/6473/7570 before, 4825/4832/4834 after. Other modes not exhaustively tested.
- Conservative presentation-only culling: interpolated position, 160 world-unit body padding, 460 for healing/special effects. Same snapshot narrow-camera test 2000 bodies -> 1405; full/cull/full 416.92/444.22/403.14 FPS. Compact courtyard normally displays all bodies.
- Ordered contiguous atlas triangle batches, graves beneath team rings, live bodies above. Existing art, tint, pose and roster ordering preserved; no texture replacement. Auto threshold 1000 roster entries; diagnostic override available. At 2000 same frozen snapshot, individual/batch/individual 413.65/511.17/433.52 FPS (+20.67% versus average controls). Render server CPU cost 1.3732/.8804/1.3248 ms per frame; native presentation .351/.4193/.3381 ms; 10 body batches. Screenshot review found no major visible difference, not pixel-identical. Threshold is conservative, not proven optimal.
- 5000 allowed only in Engine6 courtyard profile as extreme diagnostic. No changes to default campaign roster, safe landing, AI or damage rules.

## Rendered workload
RTX 3060 Ti/i5-12400F, 1920x1080, GL Compatibility, uncapped/VSync off, physics 60Hz. Durable artificial HP, stationary camera, 2s warmup+5s measurement. Active fixture kills 20 or 40 allies, requests E, Q, shield and player projectiles. All cases zero legacy AI ticks. These are differing active runs, not an exact before/after comparison. Raw evidence and logs kept.

| Units | Individual initial FPS | Batch trial FPS | Last ring-pool trial FPS | Last P99 ms | Last max ms | Last revival |
|---:|---:|---:|---:|---:|---:|---|
|200|558.67|673.23 (individual)|634.71 (individual)|3.272|5.374|yes|
|500|464.29|580.67|607.60 (individual)|2.983|4.409|yes|
|1000|478.26|521.13|505.63|4.752|7.295|yes|
|2000|305.99|451.17|411.74|6.425|9.024|yes|
|5000|144.57|264.57|238.84|17.459|29.135|no|

5000 E queue completed but no revival in extremely crowded 1280x720 world geometry; no weakening of valid landing constraints. Peak/99th percentile exceed 8.33ms. Not stable 120 FPS or approved playable density. Last trial compute mean ~4.75ms/tick including director, max 21.253ms. Additional AI/projectile and submission profiling needed at that extreme. 2000 last max also exceeded 8.33ms.

## Remaining blocker
All three GUI scale runs emitted GL Compatibility 'Parameter multimesh is null' at transitions. Clear/hide before release, force_sync and a persistent ring-resource pool were investigated; persistent pool did not solve it and is reverted. Final build uses original ring ownership plus explicit clear/hide, and the validated body-batch/cull/lifecycle changes. Exact failing mesh owner and baseline presence not established; cannot claim GL transition errors fixed. The final rebuild is checked headless; last GUI trial was before pool revert. No more GUI runs in this task because the separate user focus-theft plan requires development environment resolution. Do not remove rollback/debug or necessary legacy specialist adapters before full rendering/normal-play approval. No boss GPU remeasurement or audio listening in this turn. Only redundant cache clearing consolidated. Remaining: console focus P0, targeted GL transition resource lifetime reproduction, manual specialist/audio and ordinary HP play, 5000 landing/latency investigation, then safe unused-code removal.

## Final source regression
C++ rebuild successful. Headless 1058 counted assertions passed (33 lifecycle, 16 special visual, 104 visual feedback, 515 campaign, 42 default route, 21 special encounters, 74 common HUD, 16 health, 114 HUD cache, 123 boss contact), plus combat audio and damage number suites. Default route must run without --engine5-playtest; initial invocation with wrong flag was corrected and passed. No shutdown warnings in final lifecycle/campaign/route checks.
