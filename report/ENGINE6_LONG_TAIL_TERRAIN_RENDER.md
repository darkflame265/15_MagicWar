# Engine 6 long-tail terrain and village rendering checkpoint

Date: 2026-12-10. Reference: 8ac10fe. Godot 4.7.2, GL Compatibility, 2560x1440, uncapped/VSync off. DBD closed. No live user data changes, rule changes, map resizing or legacy deletion.

## Changes
- Native terrain broad phase uses precomputed inclusive X/Y interval bitmasks for static 8-64 edge maps within supported coordinate bounds, with a conservative one-unit pad. Original capsule/escape and edge order/ties preserved; boolean blockage exits at the first hit. Unsupported inputs retain full scanning; setup/terrain changes invalidate the index.
- Village renderer partitions living civilian interpolated positions once per frame, preserving original half-open depth slices and roster order. Caches static footprint polygons and bounds per map; skips only distant outlines where debug/force and distance cannot reveal them. Native troops do not allocate empty legacy rendering packets. No art or animation removed.
- Independent portal fix rejects nonpositive safe rectangles before point inclusion. Existing tiny-field fallback remains INF. Applied after rendered measurements, verified headless.

## Rendered comparison
Two separate scripted runs, not matched snapshots. Durable HP, scripted attacks/shields, forced deaths in compact stress; no natural-play balance claim. Warmup followed by 8-12s regular maps, 20s each boss phase and 30s compact 5000. All 57 checks pass in each run; all native samples have zero legacy AI ticks.

| Map | FPS before / after | P99 ms before / after | max ms before / after |
|---|---:|---:|---:|
| Forest | 513.70 / 486.48 | 3.41 / 4.40 | 4.36 / 6.929 |
| Entrance | 420.20 / 479.76 | 3.90 / 3.77 | 6.21 / 5.692 |
| Village | 217.38 / 246.48 | 6.88 / 9.995 | 9.32 / 14.038 |
| Gate | 614.00 / 627.95 | 2.99 / 2.954 | 4.50 / 5.417 |
| Courtyard | 661.20 / 606.46 | 2.67 / 3.358 | 4.37 / 4.626 |
| Hall | 695.60 / 671.23 | 2.63 / 3.056 | 4.07 / 5.745 |
| Boss 1 | 435.10 / 446.11 | 4.92 / 4.591 | 8.21 / 12.711 |
| Boss 2 | 466.40 / 429.69 | 4.95 / 5.20 | 15.63 / 11.438 |
| Compact 5000 | 237.95 / 251.72 | 12.944 / 11.789 | 20.675 / 20.833 |

Compact 5000: normalized AI CPU per rendered frame 1.138 -> .808ms; AI P99 10.67 -> 9.48ms. Over 8.33ms frames 484 -> 406; over 16.67ms 4 -> 7; over 33.33ms 0 -> 0. 1920 vs 1919 ticks; same starting checksum, different end checksum. 4960 survivors, raise attempt completes but no safe positions for revival. Worst final AI scope 13.114ms. Village world CPU per rendered frame 2.223 -> 1.603ms, but tail worsens (over 8.33ms 1 -> 43); combined AI and drawing spikes remain. Forest/entrance/village have 107/89/180 edges and use fallback, so do not attribute their changes to the native bitmask. Both runs contain a physics interpolation warning from manual stepping outside the normal physics callback; not a confirmed production failure. Baseline boss projectile counter omitted BulletField; final corrected it (1265 phase2 peak). Memory snapshots saved, not a leak certification. 18 full-size captures kept locally; visually inspected representative village, boss and compact scenes, not pixel parity or full user visual/audio approval.

## Controlled native parity
Same executable, MSVC /O2, reference 8ac10fe and candidate. 80,000 contact oracle checks, 0 mismatches; 11 scenarios pass, including 2340 exact strict tick hashes. Mass raise counts match (compact 0/40, spacious 40/40). 48-edge compact 5000 mean 7.814388 -> 4.543601ms (-41.9%), P99 35.814700 -> 18.597900ms (-48.1%), director tick mean 30.182221 -> 16.030513ms. 64-edge spacious 2000 mean 1.534201 -> .626191ms. 72-edge fallback mean 1.406114 -> 1.190493ms; not evidence for indexed fallback. Two-edge compact 5000 mean 3.407665 -> 3.655613ms, P99 11.4877 -> 13.2884ms in this run; no universal speedup claim. Small set stays on full scan; timing variation and changed boolean early-exit path not isolated.

## Verification
Native build succeeds. Rendered 57/57 each; partition 783/783; ten light suites 352 counted checks plus exit suite, live config hashes/timestamps unchanged; 20 additional headless regression suites pass, including campaign 515, boss contact 123, HUD/lifecycle/specialist/audio and active 1000/2000. Portal fallback passes without errors; reference reproduced 24 negative Rect2 errors; 14 volley reach checks pass with --dev-maps (first invocation lacked required menu argument). The older village entrance test fails six default and two legacy assertions both before and after; verified using a temporary isolated copy of reference 8ac10fe and imported cache. Exact same failure labels. Old test writes GDScript-owned HP/counts directly; native-mode mismatch and legacy recruitment failures remain to investigate, not silently marked passing. Keep fallback. Existing unrelated asset import changes excluded.

## Next priorities
1. Correct old recruitment/transition test ownership and diagnose the two existing legacy failures; verify real native recruitment/handoff without bypassing safety.
2. Investigate worst-frame spikes: separate director/guard/terrain phases, extend exact spatial indexing beyond 64 edges if measured, and optimize village special rendering/AI without quality loss. Repeat matched snapshots and lightweight long-tail tests.
3. Normal-HP full campaign manual gameplay and subjective sound/animation/UI validation; verify user input/focus.
4. Plan sufficient deployment density for large battles; do not weaken resurrection collision safety.
5. Remove legacy paths only after parity and final comprehensive repeat measurements/report.

Evidence: engine6_evidence/engine6_long_tail_terrain_render.json. Local logs: performance_reports/quiet/tail_*.log; captures: performance_reports/tail_validation_visual/. Native reproduction: tools/benchmark_engine6_spatial.py --reference 8ac10fe --terrain-rich (see tool help for actual options); rendered harness tests/engine6_tail_profile.gd with --dev-maps; partition tests/engine6_village_render_partition_test.gd with --dev-maps.
