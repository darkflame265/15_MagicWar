# Engine 6 restoration: sentry checkpoint
Baseline: f4354f0, documented in 9539989. Priority 1 only.
- Native enemy sentry: hold, pursue, aim, dash, one hit, return. One engaged sentry at a time.
- Notice 255, leash 310, pursuit 2 s, windup 0.32 s, dash speed 520, reach 150, contact 28, damage 4, cooldown 1.25 s.
- Guard squad and offset imported once; posts aggregated at the 10 Hz director cadence. No legacy AI tick.
- Retains 7-column Engine 5 and 10-column Engine 6 setup compatibility; campaign sends 13 columns.
- Windows x64 Release DLL build passed. Godot 4.7.2 test engine6_campaign_test.gd with --engine5-playtest: 53 checks, 0 failures. Initial invocation without flag failed to initialize menu; corrected invocation passed.
- Gate, courtyard, hall: 50/62/77 units, 61 ticks each, legacy AI ticks 0.
- Headless courtyard durable roster, 2 s warmup, 5 s sample, 60 Hz physics, 120 FPS pacing. Historical data from engine6_evidence/engine6_comparison.csv; not fresh A/B.
| Units | Historical AI mean ms | New AI mean ms | New physics mean ms | New frame mean ms |
|---|---|---|---|---|
| 200 | 0.339 / 0.322 / 0.325 | 0.373 / 0.310 / 0.311 | 0.493 / 0.402 / 0.406 | 8.333 / 8.333 / 8.333 |
| 1000 | 1.396 | 1.353 | 1.448 | 8.333 |
Raw runs: performance_reports/engine6_sentry/ (local generated evidence). First 200 run slower; repeat means within historical range. No GPU or sentry-heavy worst-case guarantee.
Remaining: moving-target interception, golem lure, exact sentry animation/telegraph, knight and other role parity, weapons/skills/barriers, bosses, rendering and progression. Default engine and old code unchanged.
