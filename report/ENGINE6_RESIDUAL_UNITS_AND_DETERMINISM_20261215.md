# Engine 6 residual units and determinism (2026-12-15)

Parent: 929b192. Native build 2823180dc078e35d; deployed and independently loaded. DLL SHA256 2a16f7aeb4b28a8167eaf59da44debeec63b545bc980effcea43b7899bcc8d66. Raw isolated logs: performance_reports/residual_units_20261215/.

## Changes and acceptance
- Shared exact AA circle geometry, retained semantic CircleRun commands for mage/priest effects. Original order, color, interpolation, quality and combat preserved. Native-only matched profile 560/560; 24/24 pixels. Gate 1.032 -> 1.011 ms, courtyard 1.230 -> 1.211, hall 1.519 -> 1.461, boss1 1.227 -> 1.195, boss2 1.075 -> 1.083. Hall unit cycles 185.89M -> 165.67M; boss2 135.17M -> 115.98M. Render timing mixed; not universal improvement.
- LordMage opts out of two unused army-front queries; other bosses retain queries. No isolated physics timing claim. Boss patterns 21/21.
- Native exact route minimum search also used for deadline-bound selection; link batches still restricted to non-deadline search. 131/131 incl 32 authored routes and expired deadline/resume. ABBA aggregate 210436 -> 169027 us (-19.7%), subject to timing/cache variation.
- Stage capability explicitly assigned at setup, registry validates assignment and F5/F10 checks actual runtime adapter. Duel adapter still LordMage-specific. Strict F5 179/179, F5/F10 121/121, Python performance tests 18/18, local gate helper 3/3. Registry and scale reference checks pass.
- Fixed fixture seeds boss before pre-import deployment; deterministic route budget v3, civilian escape budget v4. v3 two orders internally 8/8, cross-process 7/8 (both boss traces exact, village mismatch); forest same-build cross-process mean timing +9.1%. v4 same-session 8/8 matched, 48/48, 16 rows and strict self-check 0 issues. Provisional v4 reference saved separately; independent v4 repeat and matched timing regression check pending. Old references untouched. Production budgets/randomness unchanged.
- Scale v1 19740/19740, 15/15 exact reference comparison; no counted-work regression. Mixed 1000 units/5000 requested projectiles peak 5023, headless present 3.643 -> 3.349 ms (descriptive), commands 230965 -> 230467. Row-span stress 159/159 with peak 24000 projectiles, 141545 visits, 15561 candidates and 299 contacts.
- Actual GPU, authored courtyard, durable roster and authored skills, 2560x1440 uncapped, detailed profiling; individual bodies at 200/500/1000: 247.53/106.96/49.64 FPS, P99 7.407/17.184/26.601 ms. Forced batch at 1000: 52.27 FPS, P99 27.824 ms; different live visits, not matched A/B. Both 1000 tests fully visible, not scalable capacity certification. Existing >=1000 policy unchanged. All four visits completed with revival. Original individual log tag active_default describes forced individual mode, not automatic production selection.
- Lifecycle 23/23; repeated stage switches and pin/unpin control. Boss textures 366084509 -> 579316298 -> 366084509 bytes. Short check only, not long-session leak certification.

## Final 12s live diagnostic
2s warmup + 12s measurement, 8/8 >=500 mean FPS, 3/8 >=650. Not 30s acceptance or matched previous live workload. No legacy fallback. Boss manual-tick MultiMesh interpolation warning remains.

| Stage | Mean FPS | P99 ms | Max ms | Peak projectiles |
|---|---:|---:|---:|---:|
| forest | 732.2 | 2.375 | 4.060 | 0 |
| entrance | 934.8 | 2.012 | 3.133 | 2 |
| village | 690.7 | 4.078 | 7.628 | 2 |
| gate | 606.8 | 3.182 | 4.068 | 7 |
| courtyard | 636.1 | 2.857 | 4.100 | 14 |
| hall | 582.8 | 3.223 | 4.233 | 27 |
| boss1 | 647.0 | 4.264 | 6.807 | 109 |
| boss2 | 639.3 | 4.564 | 10.093 | 741 |

## Remaining work
Prioritize dense visible-unit body/info/effect submissions and GPU profiling; current 1000-unit all-visible stress remains slow. Then boss collision/query and tail costs; independently repeat v4 and run matched timing gate; full 30s live gate on all maps; longer lifecycle and full integration/CI. No FPS target, work baseline or quality weakened. No production balance change.
