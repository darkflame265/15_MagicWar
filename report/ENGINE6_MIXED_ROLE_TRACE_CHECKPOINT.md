# Engine 6 mixed-role trace and clear ranged target checkpoint

Baseline 03b036a. AGENTS.md and the retirement of passive support auras, items and relics remain authoritative.

## Diagnostic

Added tests/engine6_mixed_trace_test.gd. Fixed seed, 25 allied and 25 opposing units (shield, archer, mage, cleric, knight, skeleton, giant skeleton), ordinary HP, identical initial positions and two terrain conditions (open and one wall). The default individual campaign AI path and the authoritative native campaign run for 360 ticks each, with samples at 0/60/180/360. No player involvement, pursuit, artificial replenishment, or durable HP in this diagnostic. Record living count, current HP sum, shot count, cumulative travel and displacement per role/team. Legacy shots counted by changes in shot_flash_until; native shots by discrete Shot events. Diagnostic queries read native state each tick only in the test, outside timed combat; not an in-game data bridge. The test asserts valid finite states, matched initial group state, no legacy ticks on native side, no ward/group volley activity. It deliberately does not assert exact result parity yet. This is a controlled synthetic campaign battle, not the full real-map player fight. Existing integration tests cover the real supported gate/courtyard/hall maps separately.

## Applied

Current IndividualCombat._clear_ranged_target_ai_impl selects the closest unobstructed enemy inside firing range when the planned target is screened, before moving to a firing post. Native director previously selected a nearby target without this alternate check. Add a blocked-target-only spatial search during director planning for normal archers/mages, excluding player hunting. Use current firing reach and stable roster tie order, with native terrain collision. No new tactical behavior or changes to stats. Optimize nearest visible target query by visiting concentric 64px grid rings, pruning cells by lower-bound distance and stopping once all unvisited cells are farther than the best candidate. No extra all-unit script scans or per-tick target export.

The focused three-unit terrain fixture asserts aim at the clear alternate and actual shot at that target. The optimized version reproduced all group-level traces from the initial implementation in both terrain scenarios. Before/after traces in engine6_evidence/engine6_mixed_trace.json.

## Results

In the wall scenario, total archer + mage movement per side (sum of path length, px):
- Allied: legacy 18.096, native before 211.861, native after 0.
- Enemy: legacy 0, native before 207.111, native after 0.
Both sides still fired 20 archer and 10 mage shots in each six-second run. Native no longer needlessly relocates in that fixture; small allied movement difference and other role differences remain. Open scenario unchanged. Living totals at tick 360 (allies/enemies): open legacy 17/20, native before and after 18/20; wall legacy 18/19, native before 19/19, native after 18/20. In wall scenario native knight HP, giant HP and cleric movement differ; not proof of overall balance equivalence. Exact normal target scoring, player participation, sentry, pursuit, cleric/knight/skeleton and real-map trace still need checks. No retired aura/item/relic or obsolete group tactics restored.

## Performance

Five-second headless courtyard durable-roster benchmark, 60Hz physics, no scripted player attack. Prior sample from 03b036a. Intermediate full-range candidate scan and final ring-pruned version. Different combat workloads: peak bullets increased; do not interpret as a controlled same-workload optimization or actual FPS.

| Units | Version | AI mean ms | P95 | P99 | Max | AI >8.33ms | Peak bullets |
|---:|---|---:|---:|---:|---:|---:|---:|
|1000|prior|0.964|1.902|2.412|2.915|0|260|
|1000|intermediate|0.958|2.057|2.547|3.377|0|326|
|1000|final|0.923|1.881|2.442|2.792|0|326|
|2000|prior|1.854|3.740|4.753|5.693|0|327|
|2000|intermediate|2.073|6.439|8.442|9.383|4|572|
|2000|final|1.867|4.223|5.613|6.440|0|572|

Final physics mean 1.030/1.968ms. Zero legacy AI ticks. Means remain inside 2ms/1000 and 4ms/2000 goals. Final tail at 2000 remains higher than prior; the intermediate spikes were not present in the final single run. No rendered FPS claim. Evidence engine6_evidence/engine6_mixed_alternate_performance.json.

## Verification and next steps

Release DLL built using quiet runner. Engine 6 headless 505/505; mixed trace failures=0 before/after and final; legacy AI roles 45/45, crowd melee 31/31. No GUI or PowerShell child windows intentionally opened by validation; MCP parent shell visibility not verified. No manual graphical test. Existing default F5 and unrelated work retained.

Next: continue matched-role diagnostics, especially normal target scoring and cleric/knight/skeleton movement and HP, then active player/sentry/pursuit mixed traces and large active-input shield/Q/E/weapon stress. Extend all combat maps/bosses only after the current behavior is sufficiently verified; then visuals/audio, campaign/save, actual rendered FPS, F5 switch and old engine cleanup. Do not restore retired features.
