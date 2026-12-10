# Engine 6 B: rendered validation and spatial optimization

Reference: `5162031`. RTX 3060 Ti / i5-12400F; Godot 4.7.2 debug GL compatibility; uncapped, VSync off. Existing editor left open. Test user data isolated.

## Scope and correctness

- Projectile candidate AABB rejection before exact circle/shield contact; conservative shield envelope and non-unit facing fallback. Original candidate order and collision rules retained.
- Shield-only spatial grid preserves insertion/traversal order; common insertion for rebuild and raise paths. Native DLL rebuilt.
- Removed only retired unreferenced `knight_dodge.gd` and UID. Shared legacy fallback retained pending complete manual parity.
- Eight same-executable C++ parity cases passed, including 1320 strict matching tick hashes and two 40-grave mass raise cases. All first mismatches = -1. Compact resurrection completes E with zero safe positions; spacious raises 40/40. Not a guarantee of 5000 playable units on existing maps.

## Rendered route

Initial baseline launched with `--engine5-playtest`, which selected diagnostic scene instead of normal route. Its route failed; independent stress data completed. Corrected separate 1080p route: 64/64. Final combined route/stress at 1440p: 76/76. Seven maps with normal HP 20, authored laser cost and shield. Some remaining foes were force-killed; exit dwell dispatcher used after scripted relocation. Boss awakening and victory use controlled projectile damage. Not a full natural/manual campaign. Synthetic TAB/Alt+Tab/ESC and audio player retrigger guard passed; captures reviewed, no subjective audio or OS focus/IME certification. No GL errors in corrected/final logs. Three sequential GUI runs.

| Map | Normal ticks | HP start/end | Fixture kills |
|---|---:|---:|---|
| forest | 73 | 20.0/20.0 | 0 |
| entrance | 90 | 20.0/20.0 | 7 |
| village | 90 | 20.0/20.0 | 27 |
| gate | 90 | 20.0/20.0 | 9 |
| courtyard | 90 | 20.0/20.0 | 12 |
| hall | 90 | 20.0/20.0 | 15 |
| boss | 90 | 20.0/20.0 | controlled projectile fixture |

## Actual active samples (2560x1440)

2 s warmup + 5 s samples, 419/420 physics ticks total, all native (0 legacy ticks). Separate runs with different initial route and workload; descriptive comparison, not matched proof of rendering gain.

| Units | FPS before / after | P99 ms before / after | Max ms before / after |
|---:|---:|---:|---:|
| 200 | 648.8 / 675.1 | 2.765 / 2.691 | 4.085 / 3.829 |
| 500 | 581.9 / 631.6 | 3.231 / 2.798 | 4.796 / 3.769 |
| 1000 | 506.2 / 545.2 | 3.812 / 3.326 | 5.049 / 4.350 |
| 2000 | 440.3 / 451.5 | 4.988 / 5.083 | 6.567 / 9.387 |
| 5000 | 252.3 / 271.3 | 13.256 / 12.255 | 15.082 / 18.303 |

5000: AI P99 10.916 -> 9.725 ms; frames >8.33 ms 80 -> 80; >16.67 ms 0 -> 2. Worst frame worsened. Same-state frozen 500 individual/batch/individual: 667.28/640.53/670.13 FPS; 5000: 266.23/313.82/260.81. Keep batching threshold >=1000; captures differ (not pixel exact). Boss P1/P2 final 517.8/531.2 FPS, max 7.14/7.11 ms; short samples, no guarantee of long-run behavior.

## Same-executable C++ spatial parity

| Case | Mean before/after ms | P99 before/after ms |
|---|---:|---:|
| small | 0.044475 / 0.042044 | 0.182400 / 0.165300 |
| medium | 0.373371 / 0.371184 | 1.026100 / 1.062800 |
| large | 0.930221 / 0.863635 | 2.894400 / 2.714200 |
| compact_5000 | 3.349452 / 3.086499 | 11.785800 / 11.306900 |
| spacious_5000 | 1.903972 / 1.825262 | 6.481200 / 6.014800 |
| no_escort | 0.017911 / 0.018283 | 0.037800 / 0.043800 |
| compact_raise_40 | 3.319463 / 3.000510 | 13.603500 / 10.038600 |
| spacious_raise_40 | 1.826280 / 1.744613 | 5.241200 / 4.719300 |

Compact 5000 director tick mean 9.728434 -> 8.778589 ms (-9.8%). Compact 5000 mean -7.9%.

## Memory (Godot counters, MiB)

| Point | Static | Video | Objects | Nodes |
|---|---:|---:|---:|---:|
| boot | 213.2 | 455.1 | 3317 | 304 |
| route_forest | 243.2 | 456.9 | 3366 | 304 |
| route_entrance | 314.3 | 472.4 | 3438 | 305 |
| route_village | 305.7 | 473.7 | 3775 | 305 |
| route_gate | 277.0 | 472.6 | 3774 | 305 |
| route_courtyard | 249.9 | 486.1 | 3839 | 305 |
| route_hall | 246.0 | 479.0 | 3898 | 305 |
| route_boss | 246.9 | 580.2 | 4149 | 307 |
| after_route_reset | 223.4 | 482.6 | 3494 | 306 |
| active_200 | 240.5 | 497.6 | 4352 | 309 |
| active_500 | 244.7 | 497.6 | 5441 | 309 |
| active_1000 | 251.0 | 497.7 | 7254 | 309 |
| active_2000 | 264.4 | 497.9 | 10881 | 309 |
| active_5000 | 305.8 | 516.4 | 21760 | 309 |
| boss_phase_1 | 235.9 | 605.6 | 3913 | 307 |
| boss_phase_2 | 236.0 | 602.5 | 3913 | 307 |
| after_stress_reset | 234.5 | 503.3 | 3519 | 306 |
| after_arena_free | 154.8 | 469.4 | 1982 | 2 |

Peak static 374.9 MiB. Video counter is engine allocations, not measured physical process VRAM. OS sample active1000 working set 713 MiB/private 1185 MiB; NVIDIA system-wide 1836 MiB. Baseline frozen5000 725/1175 MiB, system-wide 1877 MiB; after exit 1331 MiB. Different loads; not a before/after memory comparison. Resource counters fall after arena free, not proof of absence of leaks.

## Regression and remaining work

10 light suites: 352 individual checks plus exit suite, live config contents and timestamps unchanged. 18 additional headless suites: 1154 counted checks plus aggregate suites. Final rendered checks 76/76; C++ 8/8. Keep normal gameplay rules, art, map geometry, and previous user modifications unchanged.

Remaining: full natural campaign with manual inputs, subjective audio and real OS focus, longer ordinary-map/boss frame traces, compact 5000 tail and safe deployment density, final legacy fallback removal only after parity.

Evidence: `engine6_evidence/engine6_b_validation.json`; local logs `performance_reports/quiet/b_*.log`, captures `performance_reports/b_validation_visual/`. Reproduce normal route using `tests/engine6_b_validation.gd -- --route-only`; combined use `-- --dev-maps --b-1440p --skip-frozen`. C++: `tools/benchmark_engine6_spatial.py --reference 5162031`.
