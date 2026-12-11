# Engine 6 scalability and performance regression gate
Base 9cdf3aa, 2026-12-11.

## Content scalability policy
AGENTS.md now requires data-first registration with existing native simulation, depth/occlusion, retained rendering, HUD, projectile and lifecycle systems. New role/stage paths need explicit ownership registration and functional/rendered fixtures; existing native-map eligibility is still type-based, so arbitrary new map or boss types are not automatically supported. No guaranteed FPS independent of content/load/hardware. Do not restore retired AI/items or lower quality to pass.
tools/check_engine6_performance.py compares matching scenario evidence; >5% mean or >10% P99 frame time regression flags review, native legacy ticks must be zero, renderer/cap/VSync and workload metadata must match, missing new scenario fails. --require-target separately checks 800 FPS. Five Python unit tests pass. This is a manually invoked regression gate, not CI, and metadata matching alone does not prove identical full attack traces. New scenarios must be registered in the benchmark and baseline explicitly.

Reproduce:
python tools/run_quiet.py --allow-gui --timeout 130 --log performance_reports/quiet/scalable_render.log godot -- --rendering-method gl_compatibility --script res://tests/engine6_scalable_profile.gd -- --dev-maps
Use isolated user path from log, engine6_scalable_gate.json:
python tools/check_engine6_performance.py report/engine6_evidence/engine6_duel_buffer.json <current-gate.json>
The current production forest cache is disabled; matched harness explicitly enables it for experiment.
## Render experiments
RTX 3060 Ti, GL Compatibility, 2560x1440, cap0/VSync0, fixed-state ABBA 2 seconds per sample. Forest exact transformed-sprite candidate cache pooled 770.47 -> 779.86 FPS (+1.22%); original target vs cached 480 assertions, including rotating tree. Active traces not proven faster, so keep diagnostic disabled. The cache invalidates exact transform, texture, bounds, depth, ordered relevant points and lifecycle; original fade/order unchanged. Forest player depth packet remains incomplete.
Aura vertex experiment moves 12 time-only mote computations to quad vertices, four isolated images pixel-identical (max channel delta 0). Fixed phase2 ABBA pooled 533.17 -> 532.39 FPS (-0.15%), P99 mixed/worse; reject and restore original production shader. Prototype remains in tests only. No graphic quality, combat, AI, or native DLL change.
Both active all-map trial runs 543 checks pass; no sampled legacy ticks or >16.67ms frames. Separate active trials differed in workload and general FPS, including unchanged maps. Gate flagged 18 issues comparing second trial to prior baseline, including mean/P99 regressions and workload mismatches. Do not call this a speedup or assign causes without matched active tests.
| Map | prior 9cdf3aa | shader + forest trial | original shader + forest trial |
|---|---:|---:|---:|
| forest | 612.07 | 578.97 | 482.64 |
| entrance | 852.40 | 813.68 | 672.65 |
| village | 657.07 | 586.79 | 476.58 |
| gate | 838.52 | 839.65 | 640.46 |
| courtyard | 892.29 | 857.64 | 794.79 |
| hall | 822.10 | 912.88 | 848.73 |
| boss1 | 715.02 | 653.06 | 592.01 |
| boss2 | 699.68 | 621.85 | 565.59 |

Final default after disabling experimental forest cache: headless campaign 503/503, gate unit tests 5/5. No full rendered rerun after disabling it; the trial values above are not final-default FPS. Matched test initial parse failure from inherited member name corrected; 4/4 fixed-state assertions subsequently pass. No new export or manual visual/audio/play acceptance. Existing unrelated import/UID changes preserved.
Remaining: reproduce active baseline with repeated controlled workloads and stable machine state, profile render submission and phase2 shield, then active ray/buffer and native mirror A/B; finish forest depth-safe player packet and Village A dynamic batching. 800 FPS not reached.
