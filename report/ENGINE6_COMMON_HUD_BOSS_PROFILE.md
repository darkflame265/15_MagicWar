# Engine 6 common HUD, boss rendering profile and TAB refresh

Baseline 2d03caa. User reported normal hall/courtyard 600-700 FPS but Lord duel 200-400 FPS, and explicitly requested common optimization rather than map-specific exceptions. No combat, AI, cooldown, damage, graphics resolution, input binding or save rules changed. No retired items/relics/set/aura or tactics restored.

## Implemented
- Removed the native LordGate / non-bullet-hell / inspection / shop / debug gating from common HUD retention. Information and skill overlays use approximately 60 Hz scheduling on all maps, including civilian, duel, entry, legacy and debug paths. Immediate invalidation on weapon, ability availability, shield, lightning variant, map, hover slot, viewport, inspection/shop/debug mode change. Existing direct redraw hooks retained. FPS/bullet readout sampled at 4 Hz in campaign HUD. Continuous numbers remain bounded-frequency, not a fully event-driven per-label implementation.
- Separate full-rate camera/cursor-dependent motion canvas (precision hit circles/focus ring, offscreen arrows, inspected target tooltip). Inspection banner and static control hint stay retained; margins behind HUD retain draw commands until projected arena/viewport bounds change. World, player, troop interpolation and actual boss pattern drawing are still full rate. Clear old overlay on transitions. Resources retain the previous independent exact-HP/MP effect updates.
- Retained skill base canvas: background, shadow and icon drawn only when 7-bit availability/cooldown dim-state signature, lightning variant or size changes. Border/key label/cooldown/ready highlight and tooltip still update at common HUD cadence. Old full-rate benchmark override draws complete slots for comparison. This is group-level icon retention, not separate textures or a new atlas. No icon or key binding replacement.
- Boss warning meshes: convergence and blade sync use the same discrete barriers.clock, owner and phase that the old per-render-frame sync used. Retain identical transforms/materials between physics ticks; do not reduce rendering frame rate or change actual warning geometry/timing. Still sync each changed combat tick/owner/phase, clear on leaving encounter. Keep boss sprite, attack marker, presentation and shader rendering full rate. Explicit diagnostic full-sync override.
- Added timings for moving HUD, skill icon base, boss draw, visual sync, warning sync, boss logic, duel submit and event/mirror. Keep nested phases distinct, not additive.
- TAB menu uses shared aged-brass/dark violet/pale text palette; roster per-role survival bars, original counts and stats retained. Preserve four existing tabs and actual upgrade content. Scale logical layout from minimum 1920x1080 to smaller viewport, preserve mouse mapping through actual canvas transform and resize callback. Shader colors harmonized. No full reorganization or new progression system. Real 1080p and 720p captures of four tabs.
- Boss HUD visual review found pre-existing literal question marks in phase labels and Korean awakening title. Replaced with valid text, added contrasting cast/status backing, font fit, and moved central boss panel down at narrow viewport widths (inspection safe area follows). Final text/panel refinement occurred after the single GUI measurement and was tested headless, not separately rendered.

## Rendered comparison
Run:
    python tools/run_quiet.py --allow-gui --timeout 150 --log performance_reports/quiet/boss_hud_ab.log godot -- --rendering-method gl_compatibility --script res://tests/engine6_boss_hud_profile.gd -- --engine5-playtest

One rendered Godot 4.7.2 debug process, RTX 3060 Ti / i5-12400F, 1920x1080, GL Compatibility, uncapped, VSync off. Actual F10 Lord duel, all 77 durable allies and 10000 player HP (fixture only); no scripted player fire except actual projectile to trigger original awakening for phase 2. 2s warmup, 5s measurement per variant. A = full-rate HUD and warning sync; B = common HUD and retained icons, full warning sync; C = common HUD plus tick-based warning sync. A already uses the split moving/margin overlay; it is a full-rate diagnostic control in the new code, not an isolated checkout of 2d03caa. Native army and boss-aware projectile solver unchanged. Each phase stays in intended phase, retains all 77 units, zero legacy AI ticks. Actual boss attacks and casualties/damage/patterns differ between runs despite same seed, likely time and encounter random variation; peak bullets and boss HP are explicitly reported. Six samples, one each variant per phase, not a controlled fixed attack trace or repeated equal-workload benchmark. Use as evidence of actual bottleneck and reduction in repeated HUD work, not proof of causal total FPS improvement or guaranteed 500-700 FPS.

| Phase | Variant | FPS | P99 ms | Max ms | Peak bullets | Boss HP start/end |
|---:|---|---:|---:|---:|---:|---|
|1|A|325.99|5.878|27.333|839|598/578|
|1|B|457.79|4.296|27.601|537|598/558|
|1|C|496.39|4.314|5.687|820|598/541|
|2|C|507.72|4.249|6.007|116|300/287|
|2|B|463.46|4.465|5.979|81|300/275|
|2|A|347.65|6.463|12.020|1083|300/242|

A to C observations +52.3% and +46.0% FPS. B to C has changed attack workloads, so do not attribute all observed delta to warning caching. One optimized phase just below 500. C max below 8.33ms in these samples, not a general guarantee. No hall remeasurement in this task, no live user playthrough. A/C HUD and warning call counts include warmup (approximately 7s); detailed timing samples use measured window (5s).

| Measured ms/display frame | Phase 1 A | Phase 1 C | Phase 2 A | Phase 2 C |
|---|---:|---:|---:|---:|
| Render server CPU | .8612 | .8005 | .8217 | .7977 |
| Render server GPU | .5687 | .5308 | .6332 | .5443 |
| Skill HUD | .5106 | .0253 | .5120 | .0245 |
| World draw | .3299 | .3094 | .3124 | .3058 |
| Lord draw | .2944 | .2238 | .2231 | .2099 |
| Physics total | .2300 | .1449 | .2065 | .1304 |
| Process CPU | .1050 | .0869 | .1122 | .0962 |
| Info HUD | .0951 | .0134 | .0970 | .0132 |
| Battle AI total (nested) | .0975 | .0638 | .0882 | .0605 |
| Duel mirror (nested) | .0458 | .0303 | .0423 | .0287 |
| Duel submit (nested) | .0281 | .0180 | .0260 | .0174 |
| Bullet update (nested) | .0420 | .0226 | .0328 | .0141 |
| Moving HUD | .0441 | .0420 | .0435 | .0423 |
| Warning sync (nested) | .0159 | .0016 | .0110 | .0024 |

Totals normalized by display-frame count. CPU/GPU/server timings overlap and nested scopes must not be summed. Skill HUD cost drops about 95% in these samples. Info draws phase1 2295 ->394, phase2 2377 ->394; motion draws follow actual render frames 2295->3322 and 2377->3446; warning syncs 2295->419 and 2378->419. In optimized phase1 77-unit duel, most measured army AI time is submit/mirror (0.0483 vs inclusive 0.0638 ms/display frame); do not claim all AI computation is this cost. Native compute remains a smaller scope; common battle AI not the largest remaining burden. Rank remaining rendered scopes: render server CPU, GPU, world draw, boss draw, physics, process, moving HUD, skill HUD. Further optimization should use fixed recorded attack/actor/camera trace, examine rendering submission and boss/world draw, then bounded specialist sync if warranted. Do not remove or degrade attack warnings or simplify active AI blindly.

## Verification and limitations
- 74 common HUD tests cover 7 maps, immediate weapon/variant invalidation, retained base and diagnostic override, precision overlay/transition, warning same-tick/new tick and owner clearing, responsive layout scale and inverse mapping, boss offsets. Initial test-only inference error corrected. 16 health, 114 hover, 515 campaign, 42 default route, 21 special encounter, 123 boss projectile checks pass (905 total). Existing headless cleanup warnings (7 RID/46 resources and varying ObjectDB) persist; rendered six-stage test warned 14 GL textures, 3357 objects, 53 resources. No exact same repeated-boss baseline for leak count, do not claim new leak or fixed leak. No DLL change.
- Captured and reviewed phase1/2 boss HUD and 720p four-tab contact sheet; 1080p four-tab captures also saved locally. Captures at durable fixture HP, not normal balance. Final boss text/status and narrow panel refinements verified by headless checks, no second GUI run. No manual input/motion/awakening visual approval. User settings not intentionally saved; actual window resized within one benchmark process.
- No unrelated user .import, UID, translation changes staged.

## Remaining priorities
1. Actual user F5 boss/hall playtest at normal HP, movement and active casting. Fixed scripted trace for both boss phases and same-camera hall; investigate render-server/world/boss draw only from measured bottlenecks. Common HUD policy applies automatically to new maps. No map-name gating.
2. Remaining TAB and boss/UI refinements from actual play; restore active movement/attack/hit/grave/rise graphics and sounds. Validate feedback and all normal scenario transitions. No retired content.
3. Stability/resource cleanup warnings, rendered large-scale 200/500/1000/2000 then 5000 if supported, final optimization and old code cleanup after verified replacement.
