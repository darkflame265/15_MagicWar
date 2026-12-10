# Engine 6 render lifetime and exact spatial search (2026-12-10)

Reference commit: 0c6efba. Scope: solve transition GL errors, measure current real rendering, improve high-density CPU searches without changing game rules. No campaign map size, balance, art/audio/HUD design or legacy fallback removal.

## Root cause and correction

The retired stage's ResurrectionFx owned landing ring/beam and rise MultiMeshes while retained arena canvas commands still referenced their RIDs. Merely freeing the native host did not cause the reproduced error. Keep the rendering resources in an arena-owned pool shared by stage spell effects; individual effects keep their own cast time, locations and drawing indices. A standalone effect still owns a private default pool.

Single-window rendered probe: no-FX control 0 errors; old private FX pool with two visible landings 8 errors at stage reset, after native host stopped; arena pool with same two landings 0 errors, and mesh weakref retained after reset. All subsequent fixed scale/boss samples 0. Final rebuilt DLL run with --fixed-only 0 errors throughout, including exit. Log signatures and counts verified, not inferred from exit status. Headless lifecycle 33/33. Test harness deliberately produces the known 8 baseline warnings unless --fixed-only.

## Native optimization

Reuse the existing 64-world-unit crowd grid to find the exact nearest living eligible escort for large candidate sets, preserving lowest roster index on ties and conservative boundary pruning. For fewer than 64 candidates retain a simple linear scan; prepare candidate lists once per team per director pass. Stop boolean occupancy/path-danger searches at the first blocker, retaining identical bounds and predicates. Do not alter director interval, AI rules, attack cadence or resurrection safety.

Same executable, MSVC /O2, old header extracted from 0c6efba and new header compiled together. Six strict fixtures matched all 1320 tick hashes; two 40-grave fixtures both complete E queue and reproduce expected revives. Compact 40-grave first mismatch tick 95 (existing wall-clock 1.5ms E budget can alter tick scheduling), do not claim exact tick parity for mass resurrection. First strict compact run mean 3.813 -> 3.292ms (-13.7%); final repeat below.

| Fixture | Reference mean ms/tick | Candidate mean ms/tick | Reference P99 | Candidate P99 |
|---|---:|---:|---:|---:|
| small | 0.043 | 0.042 | 0.179 | 0.172 |
| medium | 0.410 | 0.386 | 1.460 | 1.190 |
| large | 1.009 | 0.958 | 3.611 | 3.556 |
| compact_5000 | 3.945 | 3.239 | 16.717 | 11.414 |
| spacious_5000 | 2.452 | 1.958 | 9.653 | 7.511 |
| no_escort | 0.030 | 0.023 | 0.136 | 0.090 |
| compact_raise_40 | 3.800 | 3.293 | 15.137 | 11.636 |
| spacious_raise_40 | 2.332 | 1.867 | 8.674 | 5.091 |


Strict compact 5000 mean -17.9%, P99 -31.7%, director cumulative time -43.6%. Synthetic 3840x2160 field has 9x the area of 1280x720. Wide 40-grave fixture revived all 40 both versions; compact fixture 0/40 both versions, queue finished. This diagnoses density/landing capacity, not a resurrection rule change or a guarantee every larger map will work.

## Real rendered measurements

RTX 3060 Ti, Godot GL Compatibility, 1920x1080, uncapped, VSync off, 2s warmup and 5s sample. Durable HP/scripted active input, not ordinary campaign. First run after FX pool change with prior DLL; second run after spatial optimization and DLL rebuild. Body batching active for >=1000. These are separate runs, not a controlled FPS A/B. Boss attacks/HP and OS load can differ. No claim of rendering FPS gain from native microbenchmark.

| Scenario | FX pool FPS | Final FPS | FX pool P99 ms | Final P99 ms | Final max ms |
|---|---:|---:|---:|---:|---:|
| 200 | 625.91 | 658.19 | 3.118 | 2.739 | 3.501 |
| 500 | 588.57 | 560.17 | 2.997 | 3.636 | 5.228 |
| 1000 | 542.59 | 508.53 | 3.582 | 4.197 | 5.837 |
| 2000 | 447.19 | 405.00 | 5.830 | 5.883 | 9.020 |
| 5000 | 252.96 | 242.78 | 16.398 | 14.043 | 17.199 |
| Boss phase 1 | 407.67 | 432.30 | 5.612 | 5.330 | 32.277 |
| Boss phase 2 | 454.76 | 520.31 | 4.753 | 4.146 | 36.502 |

Both runs completed 419-420 physics ticks per sample, zero legacy AI ticks; 200-2000 revived, compact 5000 did not. Boss phase tail spikes remain despite good mean FPS; do not mark boss performance complete. Earlier phase 1/2 results ~496/508 FPS are different workloads. Final FPS not uniformly improved; 5000 p99 improved across observed runs, causality not isolated.

First fixed pool sample at 5000 normalized ms/display-frame: physics 1.202 (AI nested 1.183), render-server GPU 1.016, process .982 (native present nested .909), render-server CPU .915, world draw .451. Boss phase 1 render-server CPU .949, GPU .580, lord draw .364, world .281, physics .185; phase 2 .890/.589/.245/.274/.166. Overlapping scopes, not additive. Final headless active stress 1000/2000: mean physics .807/1.488 ms, P99 1.998/3.764, both revived. Further rendering optimizations require matched workload profiles, especially boss hazards/world commands; do not lower telegraph visibility or blindly throttle animation.

## Regression and remaining work

After new DLL build: lifecycle 33, campaign 515, default route 42, special encounters 21, special visuals 16, visual feedback 104, common HUD 74, health feedback 16, HUD cache 114, boss contact 123 = 1058/1058. Audio cooldown and damage-number merge/layout tests passed; active combat stress 1000/2000 passed. Default route invoked without development flag. Build and both rendered runs succeeded. Real appearance/animation/audio mix and manual control/UI review still pending, not inferred from headless assertions. No old engine deletion until normal-play parity is verified. Existing unrelated import files left untouched.

Evidence: engine6_evidence/engine6_render_lifetime_profile.json (old DLL pool run), engine6_evidence/engine6_render_lifetime_profile_final.json (final DLL), engine6_evidence/engine6_spatial_search_parity.json (controlled native comparison and regression results). Repro: tests/engine6_render_lifetime_profile.gd, tools/benchmark_engine6_spatial.py, tests/engine6_spatial_search_parity.cpp. Local ignored logs: render_lifetime_profile*.log, spatial_*.log.

Next: matched boss/ordinary-map performance and spike analysis; normal HP specialist effects/audio/UI and whole campaign playtest; density-appropriate 5000 field design only with user approval; remove demonstrably unused legacy code after parity; repeat final measurements and commit.
