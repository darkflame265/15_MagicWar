# Common world render command retention - 2026-12-15

Base: 3c829d2. No native DLL, combat behavior, asset, layer Z, resolution or animation cadence change. Common F5/F10 path.

- Skip repeated empty common-ground redraws, clearing once when ownership changes. Normal native underlay is empty; retain specialist duel path.
- Eligible existing native world prefixes retain background commands by exact visual inputs (owner, entry opacity/rectangle, visible exit geometry/style, opening/progress/observer/view where consumed, forest arrival and portal clocks). The old draw path remains an explicit diagnostic reference. Dynamic layers/actor interpolation remain unchanged. Closed forward arrows reuse original packed points when shift is zero. Existing static floor and portal packet retention preserved.
- No claim that layer splitting alone caused the historical regression. The precise old 12/12 local binary/source combination was not reconstructed. Detailed profiler on/off and individual exit/boundary/terrain attribution remain open; old and current live workloads/measurement windows differ.

## Actual GL A/B
RTX 3060 Ti / 2560x1440 / VSync off / uncapped. Two sequential launches, 48 ticks and 240 presentation attempts per mode per scenario; 144 measured render intervals per mode, alternating order, same native snapshots and interpolation fractions. Detailed profiler off, viewport timing enabled. Render-cost reciprocal is not ordinary game FPS. Final run:

| Map | Reference ms | Candidate ms | Background callbacks ref/candidate | Live FPS | Live P99 ms |
|---|---:|---:|---:|---:|---:|
| forest | 1.5190 | 1.3872 | 240/24 | 637.7 | 2.735 |
| entrance | 1.6322 | 1.5708 | 0/0 | 615.0 | 2.856 |
| village | 2.0841 | 2.0904 | 0/0 | 466.5 | 4.857 |
| gate | 1.6028 | 1.4080 | 240/24 | 568.0 | 2.951 |
| courtyard | 2.2748 | 2.0672 | 240/24 | 452.2 | 4.236 |
| hall | 2.5130 | 1.9369 | 240/48 | 339.3 | 6.038 |
| boss1 | 2.2291 | 2.2024 | 240/24 | 467.3 | 5.444 |
| boss2 | 1.7449 | 1.7360 | 240/24 | 505.3 | 4.987 |

Empty common-ground callbacks 240->0 in every case. Native background callbacks 1440->168 (-88.3%). Actual draw-call count effectively unchanged, as intended. Hall render interval -22.9%, P99 3.961->2.908ms in final run; first run mean also improved but tail worsened. Forest P99 2.455->3.424ms; no uniform tail win. Village essentially unchanged. Final actual real-time sample 2s warmup + 2s measure per scenario, scripted player input, durable HP, 239-240 ticks; no detailed profiler. Peak boss bullets 533/741. Current 500 FPS per-map target not met. Prior slower 12/15 run not a matched real-time baseline. Partial in-flight GPU telemetry 70 samples: clock 735-1365MHz, GPU utilization 14-54%, temperature 42-43C; no matched CPU telemetry.

## Verification
Initial forest full-screen difference (max channel 7) traced to uncontrolled real-time prop fade; fixture aligned existing converged opacity using prior forest depth fixture method. Final 11/11 exact full viewport pairs (8 cases plus Hall opening/open/reclosed), 428 checks, failed=false. Strict F5 owner 179/179, F10 parity 93/93, stage exit 322/322. No legacy AI ticks. No user save/editor changes. Manual natural play/long-run performance pending; no new export.

Raw evidence: performance_reports/regression_20261215 (initial failed pixel test retained, final world_pair_final.log/json, telemetry.json, owner/exit/practice logs). Reproduce via tests/engine6_world_retention_profile.gd with --dev-maps and GL Compatibility, isolated bounded GUI.
