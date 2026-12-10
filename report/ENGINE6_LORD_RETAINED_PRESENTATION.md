# Engine 6 retained Lord presentation and common contact cache

Reference 7a0d863. No combat rule, attack count/damage, AI, movement, art, HUD design or audio mix change. No C++ change. Default Engine 6 campaign and legacy rollback retained.

## Applied

- Separate boss draw commands into ordered retained pattern, awakening, defense, ring, cue, beam and body layers behind the original shield/marker canvas. World-locked effects remain absolute; local layers move each display frame to the same interpolated actor position. Redraw when combat clock, owner, phase, HP or layer visibility changes. Existing attack warning meshes, phase shader nodes, real-time shield and cursor marker stay at their original cadence and Z ordering. Diagnostic full draw uses the same authored primitives in original order. No new sprite frames.
- Prepare all eight dedicated grimoire textures on entry to Lord duel, held by that boss instance rather than a global startup preload. Source was a synchronous ResourceLoader/load path inside draw via grimoire.advance_frame. It is now a cache hit during combat; fallback on absent texture remains. This removes a potential first-cast loading stall, not proof that all previously observed spikes came from disk or GPU upload. Approximately 54 MiB of raw RGBA texture pixels for eight 1536x1152 atlases; actual GPU allocation and first cold entry latency not measured. Later matched setups hit the resource cache (~0.04ms total), not a cold-load benchmark.
- Common BackgroundCollisionOutline caches exact target reveal values by discrete player position and part count; clear invalidates, geometry add invalidates, fade still advances every rendered frame. No change to collision, proximity thresholds or opacity. Applies to every map using common reveal manager. No isolated FPS gain claimed for this small optimization.

## Rendering measurements

Two GUI processes necessary: first actual trace identified different boss HP/load; second paired both draw modes within every fixed tick after adding preloading. RTX 3060 Ti, GL Compatibility, 1920x1080, uncapped, VSync off, durable artificial HP and roster. First run had hall 832.68 FPS and phase 1 full/retained 433.67/512.99 FPS, phase 2 490.50/533.72 FPS; non-identical phase1 combat, second phase1 retained/full 497.66/467.77 and peak 531/153 bullets. Not controlled A/B. First max 28.479ms vs 4.939ms phase1; phase2 4.921/5.554ms. No claim of universally removed stalls.

Final same-state trace: one physics tick, four explicit display samples for each mode with fixed interpolation fractions (0/.25/.5/.75), alternating mode order each tick. Wall-clock combat feedback paused only during paired draws, process delta zero; checksum, boss HP, bullet count and combat clock unchanged across both draw blocks. 180 ticks per phase, first 30 warmup, 600 frame samples per mode. 77 units, phase1 peak 153 and HP 598->576, phase2 peak 192 and HP 300->297. CPU scope includes Lord draw, retained layer draw and visual sync. Frame interval includes diagnostic orchestration and wait for rendered frame; not normal gameplay FPS or directly comparable to first trace.

| Phase | Full boss CPU ms/sample | Retained CPU | Full frame ms | Retained frame ms | Full P99 | Retained P99 | Full max | Retained max |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1.01406 | 0.83046 | 3.53264 | 3.32857 | 5.695 | 6.158 | 8.255 | 7.529 |
| 2 | 0.79274 | 0.71744 | 3.05559 | 2.95807 | 5.302 | 4.478 | 6.499 | 6.771 |

CPU reduction 18.1%/9.5%; paired frame mean reduction 5.8%/3.2%. Phase1 P99 regresses, phase2 max slightly regresses. Retain the measured CPU benefit; do not claim tail latency solved. Zero script/GL errors in both rendered logs. 32 rendered fixture checks, no simulation ownership changes. Screenshot pairs from frozen actual stage for phase1, authored warning/beam and phase2; differences quantified below, not pixel identity or manual visual approval. Phase1 full-screen capture is not a strict visual A/B: contact sheet review shows different native troop positions (the first presentation had not settled). The warning/beam pairs have only 12/10 changed pixels and phase2 is identical. The phase1 crop around the boss has 6360 changed pixels, 785 above 25/255; no claim of perfect phase1 parity. Actual normal HP gameplay, audio listening, small-resolution UI and visual motion approval remain open.

| Capture | Changed pixels | Max channel difference | Pixels >25/255 |
|---|---:|---:|---:|
| phase1 | 39957 | 240 | 26976 |
| warning | 12 | 41 | 2 |
| beam | 10 | 41 | 2 |
| phase2 | 0 | 0 | 0 |

## Regression

1058/1058 counted current Engine6 assertions (same ten suites as previous report), 32 rendered boss layer assertions, 37 background checks and 96 isolated boss-pattern checks pass; animation, awakening, blade, shield, audio, damage numbers and 1000/2000 active stress also pass. Earlier test-only issues: explicit bool type inference fixed. Older background fixture expected five reveal parts and 11 solids in hall, while unchanged baseline hall scene since 0d17e9f has baked corridor and four perimeter footprints, no independent props; update test to actual approved scene, no geometry restored. Older animation test alias shadowed Godot native Animation class; rename alias. Old lord_mage_test called hidden menu._select (returns immediately on hidden menu), then outdated pre-entry assumptions and stale convergence damage 1.2 / beam 1.0 expected values. Test opens real dev menu, explicitly selects legacy specialist path for direct isolated adapter calls, begins combat, expects existing baseline convergence 1.0 and phase2 beam 5.0 per target and checks per-target cooldown. Native default-route/campaign tests remain separate. No production damage or tuning modified. The original old test failures are documented; no separate old-commit Godot checkout executed.

Next priorities: capture real normal-HP same-map traces and remaining spike attribution; review specialist effects and audio quality in live play, TAB/HUD interaction and readability at smaller viewports, overall campaign stability; legacy removal only after parity and user validation. No 5000 density changes without approval. Console/IME live activation not separately verified. Two unrelated import changes and pre-existing untracked metadata remain untouched.

Evidence: engine6_evidence/engine6_lord_retained_layers.json; tests/engine6_lord_layer_profile.gd; local ignored logs lord_layer_rendered.log, lord_layer_matched_final.log, final_layer_*.log.
