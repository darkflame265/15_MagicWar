# Engine 6 AI pruning and melee lease ablation

Baseline a8b834f. User approved the revised AI-first simplification plan. Current combat rules and user-retired features take precedence over historical reports.

## Applied
- Removed native campaign troop ward planner, wall arrays, caster/anchor/grid bookkeeping, ward collision and absorption calls in melee, projectile, personal shield and direct laser/flame paths. Removed unused volley-group scheduler, membership arrays, lock/refresh flags, and fixed guard-group resident arrays. Keep zero-valued snapshot/host compatibility fields so existing absence tests and diagnostics continue to work. Older noncampaign diagnostic reactive ward and dormant legacy GDScript paths are not removed in this checkpoint. Player RMB shield, static terrain, shield soldier facing/reduction remain.
- Removed artificial normal target load penalty max(0,load[k]-3)*85 and its allocation/counting. Native candidate search remains approximate; existing blocked-target alternative and all ordinary role/attack/skill rules retained. Added fixture: six independent allied archers select the closest of two stationary targets rather than an artificial quota of three. No new tactic or item.
- Evaluated exclusive melee approach lease removal with a temporary experiment retaining eight-angle search, approach cache, attack rules and crowd push, but making every post available. Used the same native-only diagnostic before and after (8/24/64 allied skeletons against a stationary lightning-stunned high-HP enemy mage, 360 ticks, no player fire, no terrain). Counted unique attackers, damage events and sampled pairs closer than 14 px every 30 ticks. Count is cumulative across 12 samples, not simultaneous unique pairs. This is an intentionally congested single-target fixture, not a full campaign balance or visual test.

| Skeletons | Damage retained / no lease | Unique attackers | Sampled overlap pairs retained / no lease | Mean native tick ms retained / no lease |
|---:|---:|---:|---:|---:|
|8|24 / 24|8 / 8|89 / 149|0.00221 / 0.00293|
|24|72 / 72|24 / 24|885 / 1411|0.00522 / 0.00636|
|64|168 / 166|64 / 64|6550 / 9134|0.01413 / 0.01407|

Decision: reject the naive removal. It worsens crowd overlap by 39.45% at 64 units without a meaningful measured step-time advantage; smaller cohorts also worsen. Retain exclusive leases and existing approach cache in production for now. The original system still has severe overlap in this contrived fixture; do not claim it solves all crowding. A softer, bounded occupancy penalty or simpler movement plan is a future hypothesis, not an applied change. Temporary source restored to post-pruning checkpoint, DLL rebuilt and final tests passed. Diagnostic script retained for further comparisons.

## Mixed-role trace and performance
The six-second 50-unit matched diagnostic still runs without invalid states or retired tactical activity. Removing target distribution changes actual combat: living allies/enemies at tick 360, open legacy 17/20, prior native 18/20, new native 13/20; wall legacy 18/19, prior native 18/20, new native 21/20. New wall allied archer+mage travel 174.624px vs prior native 0 and legacy 18.096. Open allied shots 17/7 vs prior 20/10. This is a material behavioral difference, not improved parity; user-approved removal eliminates artificial scoring, not a claim of unchanged balance. Investigate ordinary target choice and cleric/knight movement next rather than reintroduce the artificial load penalty.

Five-second headless courtyard durable roster, 60Hz physics, no scripted player attacks. Single samples, not controlled equal-workload A/B.

| Units | Prior mean AI | Current mean AI | Current physics mean | Current AI P95/P99/max | AI >8.33ms | Peak bullets prior/current |
|---:|---:|---:|---:|---:|---:|---:|
|1000|0.923|0.833|0.914|1.889 / 2.144 / 2.450|0|326/321|
|2000|1.867|1.597|1.676|3.358 / 4.424 / 5.732|0|572/574|

All times ms, zero legacy AI ticks. 2000 engine6_present max 14.400ms and process_cpu max 14.524ms, one sample over 8.33ms each; no rendered FPS guarantee. Mean targets remain met. Do not attribute all differences to pruning without controlled repeated measurement.

## Verification
Release DLL built after pruning and again after rejecting lease experiment. Final headless Engine 6 513/513, mixed trace failures=0 (diagnostic only), AI roles 45/45, crowd melee 31/31, Engine4 failures=0, player shield area 13/13. No GUI run; quiet runner used. MCP parent console visibility and manual visual quality not independently verified. Initial scripted edit failed before writing; corrected and rerun. No default F5 change, no unrelated user changes staged.

## Revised priorities
1. Current role essentials: correct ordinary cleric idle escort (legacy nearest eligible ally behind by 135px, native prototype enemy-centered 580px), ordinary target scoring/retreat issues, knight and skeleton approach quality. Keep active rules, no retired shield bypass or projectile dodge, no exact per-unit path requirement.
2. Only benchmark-backed AI simplification: investigate softer local approach occupancy; conditional shared-field updates and staggered plans; preserve gameplay-critical behaviors. Do not remove working leases just because they look complex.
3. Active-input/large combat stress, then remaining maps and bosses, presentation/audio/UI, ordinary progression/save, rendered FPS and manual verification, default F5 switch, final old-engine cleanup. No old items, relics, sets, auras or group tactics.
