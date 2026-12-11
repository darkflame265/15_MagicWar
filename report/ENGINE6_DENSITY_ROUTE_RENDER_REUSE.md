# Engine 6 deployment density, route deadlines and render reuse

Date 2026-12-11. Reference a3dc3de. Scope: priorities 10-13. No map resizing, collision-radius reduction, E range change, AI cadence reduction or retired-feature restoration.

## Deployment and resurrection
- Existing portal wave order, first delay and interval retained. On original lane failure only, search other already-authored lane centers and extra points inside the existing 64-unit landing disks. Interleave centers; at most 96 additional probes per advance, resume cursor on next tick. Use the exact existing body and terrain clearance predicate. No change to blink/E/priest search.
- Static 150-unit mixed roster, 2400x1440, no movement, fixed 12s fixture: one portal 42 -> 51 accepted (99 still pending); three portals 126 -> 150, 10 alternative landings. All placed bodies in bounds, no overlap, legal terrain; all roster members retained. Initial fixture used unsupported five-unit cleric squad; corrected to authored three-unit groups. First alternate same-lane prototype showed no capacity improvement; cross-lane fallback adopted. 1126 checks pass.
- Compact real courtyard stress 1280x720 (921600px?) vs sum of 5000 body disks 4124911.15px?, ratio 4.475815. Complete mutually non-overlapping packing impossible even ignoring obstacles. Soft movement is still permitted under existing rules. No artificial guarantee of free landing or new arena size.
- Native landing rejects occupied positions first and uses existing exact terrain candidate index; retains original 4 rings, 16 angular samples, footprint/edge/body/player conditions. 192000 contact checks, 15/15 comparison scenarios, 3420 strict ticks; 40 graves compact 0/40 and spacious 3840x2160 40/40 both versions. No isolated E-time speedup claimed.

## Resident route deadlines
- Before starting another expensive visibility check, verify the shared deadline; preserve exact next candidate on interruption. Synchronous path unchanged. Do not promise hard deadline under geometry build or OS scheduling.
- 32 actual blocked Village A routes, 1400us slices, control A/B/B/A. Control total 84590/88137us, max 1456/1466us; precise total 95056/92537us, max 1430/1447us. Maximum excess decreases 56-66 -> 30-47us, but total CPU cost increases. 131/131 checks. Actual rendered route-advance P99 4.381ms (29 samples), prior 4.131ms; residual live spikes not solved. Keep precise guard for explicit time-budget priority, re-evaluate if it harms natural play.

## Render changes and measurement
- Native active civilian dynamic prop commands retained only when exact opacity and visible state keys match (clock-dependent smoke/hearth, well bucket state, workstation frame/effect/contact/source). Preparation still uses inline drawing; generic unused pose calculation now deferred until the actual fallback branch in both modes.
- Native contiguous atlas runs reuse exact immutable UV/colors/indices after region/color equality checks. Positions/rotation/vertices/effects full-rate; same roster order. Bounded cache eligibility <=10000 quads and <=1024 runs, cleared on teardown. Reuse interpolated ring point.
- First dynamic and index-only prototype A/B/A inconclusive (props 365/359/421 FPS; native 259/325/346). Index-only hash cache replaced; clean disabled prop control avoids key construction. Final A/B/B/A after warmup (1440p GL RTX3060Ti, uncapped), frozen checksums equal within each group:

| Fixture | Control A / B FPS | Cache A / B FPS | Control A / B P99 ms | Cache A / B P99 ms |
|---|---:|---:|---:|---:|
| Village props | 415.30 / 487.19 | 447.18 / 507.57 | 4.200 / 3.220 | 3.798 / 3.163 |
| 5000 attributes | 359.99 / 364.24 | 364.72 / 365.14 | 4.596 / 4.159 | 4.089 / 4.066 |

All four final full-frame 2560x1440 comparisons pixel-identical. Frozen prop draw submissions zero with caching; combined prop prepare+draw normalized CPU .3389/.2961 -> .2465/.2227ms per display frame. Native present .9426/.9368 -> .9185/.9185ms, modest ~2.3% isolated CPU reduction. Do not claim all active frame-rate gain from this optimization.

| Active test | Previous FPS / final FPS | Previous P99 / final P99 ms | Final max ms |
|---|---:|---:|---:|
| Village A 12s | 361.77 / 440.61 | 5.040 / 4.394 | 7.637 |
| Compact 5000 30s | 302.77 / 342.12 | 9.911 / 9.312 | 12.719 |

Distinct runs, 1919 vs 1920 ticks in compact stress, different end checksums/event counts; not matched active A/B. Final compact 0 frames over 16.67ms, still no safe E landing in deliberately overpacked field. Native present .8899ms/display frame, native AI total .5038; village prop draw .0123 and prop preparation .2116ms/display frame. Buffer allocations 56.22MB compact in both current rendered runs vs 33.12MB prior report, different benchmark setup and preceding frozen scenes; not a leak certification, further memory review needed. Rendered pause -> 1280x720 resize -> resume -> reset passes, no GUI processes left from test.

## Verification and remaining work
Native DLL build and exact parity pass. Rendered prototype 34/34 and final 38/38 checks; 1126 deployment and 131 route checks; 10 light and 17 additional headless suites pass. Live profile hashes/timestamps unchanged. Existing unrelated import edits excluded.
1. Full normal-HP campaign scripted route plus user manual play, actual sound/animation/HUD and focus review. Verify all current maps and repeated transition memory before any deletion.
2. Residual performance: preparation-phase render retention only with exact world-space sockets, active resident route tails, native render/server memory and repeated matched stress. Avoid endless optimization if user play is stable.
3. For future large battle maps, choose a capacity policy and authored deployment region based on real roster sizes; do not force 5000 into the current courtyard or weaken resurrection constraints.
4. Legacy rollback removal only after parity, then final benchmark/report.

Evidence: engine6_evidence/engine6_density_reuse.json. Logs performance_reports/quiet/density_*.log; captures performance_reports/density_validation_visual/. Reproduce: tests/engine6_deployment_density_test.gd; tests/engine6_route_deadline_test.gd -- --dev-maps; tests/engine6_density_reuse_profile.gd -- --dev-maps (rendered); tools/benchmark_engine6_spatial.py --reference a3dc3de --terrain-rich.
