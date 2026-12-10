# Engine 6 frontline guards, default route and active combat stress

Baseline ece0f45. User requested frontline-only shield soldiers and faster batched implementation, with a default-engine switch instead of exhaustive per-role trajectory parity. Preserve current game rules and retired features.

## Implemented
- Native ordinary shields no longer scan projected projectile trajectories, sum threat vectors, or store shield_threats. Removed nearest rear ally protection-position calculation. Keep enemy-facing directional blocking, existing frontline distance, local neighbor spacing, pursuit and terrain navigation. Current GDScript individual and experimental director paths also no longer compute projectile-facing or rear-ally precision correction. Old group diagnostic has no shield-specific projectile prediction; the boss's separate projectile reaction is untouched.
- Native idle/cooldown clerics select nearest living eligible friendly shield/archer/mage/knight and follow its rear at 135 px with 28 px tolerance. Remove enemy-centered 580 px idle retreat. Existing heal/raise targeting, timing and attack stats preserved. Existing pursuit escort search extended to ordinary clerics; not claiming exact mixed role outcomes.
- Normal F5 selects Engine 6 for supported mass battles. Development map menu defaults to Engine 6; explicit --legacy-campaign retains the original selection. Forest path, village entrance, village A and Lord duel still use specialized legacy encounters. Do not describe this as all-map native conversion. Existing explicit diagnostic modes remain. HUD identifies live native core, entry, clear and special encounter/import failure.
- Native safe entry can begin combat on an attack request; valid Q is queued until deployment/import and then launched via native owner, no second combat loop. Q target uses the cursor at request time, origin at actual cast. The native entry Q test checks start and transferred cooldown; manual held mouse and rendered input not verified.
- Added tests/engine6_default_route_test.gd: default F5 startup, forced defeat/recruitment in early maps, actual transition methods, native clear/export/recruitment across gate/courtyard/hall, and boss entry/120 ticks. 34 checks, zero failures. Recruited army counts 5,13,41,50,62,77; boss active HP 600. Uses forced kills and direct transition methods (not a manual playthrough or balance proof).
- Added tests/engine6_active_combat_stress.gd: actual courtyard geometry/roster fixture, 360 ticks each at 1000/2000 units, durable HP, 40 forced allied graves and E, held RMB shield, Q request, 40 repeated native bolt requests plus six direct lightning field commands. Direct field commands intentionally bypass cooldown for stress, not a proposed gameplay change. Counts recover after E; zero legacy AI ticks. Measures CPU physics/present calls, no rendered FPS.

## Verification
Release DLL built, native campaign 513/513 after final changes, legacy AI 45/45, F5 route 34/34, active stress 2/2. Route exit has known Godot resource cleanup warnings (7 RIDs, 626 objects, 46 resources). Not a new assertion failure, no claim leak fixed. Intermediate edit assertion failures occurred before completing changes; corrected. Stress test initial type-inference error corrected. No graphical window intentionally launched; quiet runner. No manual GPU/frame or full visual verification.

## Passive baseline comparison
5-second durable-roster courtyard headless, 60Hz physics, no scripted active input. One sample each, changed workloads.

| Units | Previous AI mean | Current AI mean | Current physics mean | Current AI P95/P99/max | Peak bullets |
|---:|---:|---:|---:|---:|---:|
|1000|0.833|0.751|0.831|1.292 / 1.577 / 2.023|338|
|2000|1.597|1.487|1.560|2.893 / 3.411 / 5.343|581|

Zero AI samples above 8.33 ms, zero legacy AI ticks. Current present maximum 0.642/0.924 ms; prior 2000 sample had a 14.4 ms spike, not reproduced in this sample. No controlled repeated A/B or rendered FPS claim.

## Active combat stress
| Units | Physics mean | Physics P99 | Physics max | Present mean | Present max | Peak bullets | Minimum allies |
|---:|---:|---:|---:|---:|---:|---:|---:|
|1000|0.708|1.520|2.033|0.148|0.592|332|460|
|2000|1.543|3.780|4.742|0.319|1.117|581|960|

Times ms. Direct manually stepped headless fixture, different instrumentation than passive profile. Player and troop HP durable except forced graves. Requested casts are not a measured count of contacts; E recovery explicitly checked. No rendered FPS guarantee.

## Next work, grouped rather than micro-checkpoints
Prioritize specialist-map ownership (forest and both village encounters: preserve alert, evacuation, work, recruitment and E behavior; Lord duel: preserve boss phase and attacks). Consider native common combat with bounded special-actor adapters rather than reimplementing every script decision. Then full normal scenario/visual/audio/UI and actual rendered FPS verification, cleanup only once replacement is verified. No additional exact individual AI trajectory matching unless a material defect is observed. User explicitly authorized default mass-battle rollout before full native coverage; legacy specialist paths and rollback retained. Existing item/relic/sets/passive aura remain retired. User's 30 minute task budget prevents safely implementing specialist paths in this checkpoint.
