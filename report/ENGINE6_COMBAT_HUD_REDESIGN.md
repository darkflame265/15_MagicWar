# Combat HUD design system and player vitality feedback

Baseline f1a311e. User approved the previously proposed UI redesign plan. Scope: first grouped pass (design palette, player HP/MP, skill bar, campaign tags and existing boss health/status bar). No combat, stats, AI, input binding or save changes. No retired items/relics/sets/support aura restored.

## Visual and behavioral decisions
- Dark violet panels, aged brass outline, pale readable text, purple life-vessel crystal motif (simple CanvasItem geometry, not a new character or art atlas), blue mana and existing spell-specific colors. Keep the seven existing skill slots, layout and key bindings. Selected weapon has separate upper/lower accents; low mana has !, and existing cooldown countdown gains a short 0.25s ready highlight. Existing icon atlas/emblems retained.
- HP gauge height 8 -> 15 logical px; actual fill and text reflect true HP, with four 25% bands. Normal violet, <=50% amber, <=20% crimson and LOW HP. Actual damage only: gold trail holds 0.12s then fades over 0.38s; contact edge lights for 0.12s; local horizontal shake 1..6 logical px, capped, 0.18s. No global screen shake. Heal highlight 0.28s. Low HP border pulse 1.2s, no rapid flashes, zero HP ends pulse. Death/respawn/reset or maximum HP change resets the feedback; successive hits keep remaining trail and do not accumulate shake.
- Mana gauge 15px, exact amount, AEGIS ACTIVE/NO MANA and SHIFT cooldown hint. No fake HP distortion, no change to mana costs or blocking rules.
- Campaign information tags share the same panel frame and accent stripe. Existing boss gauge is thicker, with original phase threshold and casting/defense text preserved. No new boss abilities or shield meter invented.
- HUD uses three CanvasItem layers: retained static backing (viewport/layout invalidation), independent resource draw (change or active effect only, normal cadence ~60Hz, immediate actual HP/shield/resize), existing skill draw (cached ~60Hz native LordGate path with hover invalidation). Resource effects never force a skill/icon redraw; world and precision markers keep original update rate. The old cached HUD can be selected internally by the diagnostic harness only. Static spell icons still use the existing procedural draw path, not a new atlas or baked texture.

## Verification
- 16 health-feedback tests (damage, repeat hit, trail, heal, thresholds, expiry, death, respawn, max HP, reset and panel hit bounds); 114 skill hover, 515 engine campaign, 42 default route and 21 special encounters: 708 total assertions pass. Existing route/campaign exit resource warnings remain (7 RID, 46 resources, 617/628 ObjectDB instances); not fixed in this task. No C++ DLL change.
- One actual GL Compatibility rendered Godot process, alternating cached legacy and modern HUD in A B B A order. Same 77 durable hall units, 13 peak bullets, same checksums and 480 native ticks in the recorded samples, 1920x1080 uncapped, RTX 3060 Ti and i5-12400F, 2s warmup + 5s measured per phase. No scripted player fire. Detailed profiling overhead applies equally. Zero legacy AI ticks. Existing 884.13 FPS historical B sample is not same-session control.
- Real viewport screenshots after new-HUD phases (downscaled to 960x540 for local review). Low HP screenshot captured with presentation fixture 1500/10000; outside timing window. Reviewed cropped lower UI: crystal, exact HP, gold damage trail, red low HP label, mana and all seven slots legible/no overlap in crop. Not full manual gameplay, small-resolution, boss appearance, motion or accessibility review. Captures retained locally in performance_reports/hud_redesign_visual/; not committed as game assets.
- Idle resource draws absent from measured windows (stable HP/mana); active hit feedback overhead not measured separately. One initial image transfer was truncated; used cropped JPEG for inspection. No extra Godot window.

| Phase | Average FPS | Frame mean ms | P99 ms | Max ms |
|---|---:|---:|---:|---:|
| A1 cached old | 851.96 | 1.174 | 2.510 | 4.054 |
| B1 new | 789.65 | 1.266 | 2.839 | 8.885 |
| B2 new | 817.59 | 1.223 | 2.620 | 3.568 |
| A2 cached old | 833.72 | 1.199 | 2.772 | 4.883 |

Pooled A 842.84 FPS (1.18647ms); pooled B 803.62 FPS (1.24436ms). -4.65% FPS, +4.88% frame time (+0.05790ms). New HUD pooled remains over 800 but one sample is below 800 and one maximum exceeds 8.33ms. No guarantee of 800+ or 120 FPS in every scenario. Normalized timing scopes overlap; render-server CPU 0.59768 -> 0.64348ms/display frame, GPU 0.49389 -> 0.54512, skill HUD CPU 0.04116 -> 0.04006, campaign HUD CPU 0.00671 -> 0.00918, battle AI 0.00584 -> 0.00608. Most extra measured burden is render submission/GPU, not AI or slot draw. This modest UI tradeoff is accepted for this checkpoint, not a new performance target. Retain ability to profile before any additional effects.

## Next priorities
1. Complete TAB status/army/weapon/spell/player upgrade UI consistency, check tooltip copy and layout at supported scales/resolutions. Review boss phase/status and visual feedback in real play.
2. Attack/hit/movement/graves/rise presentation and audio, including damage/defense text and optional bounded strong-hit particle, danger vignette or life-vessel sound only if useful and measured; do not add all effects by default. No fake health, no old content.
3. Full scenario stability, resource cleanup, active-input HUD performance, rendered 200/500/1000/2000 stress, 5000 only if supported; optimize observed render bottlenecks, then old engine cleanup after verification.
