# Historical 1000-unit FPS regression triage (2026-12-15)

User recalled 500+ FPS with 1000 units. Found the original recorded measurement at 7a0d863 (2026-12-10). Current production checkpoint is a9730fea1973b9e8 / a0045a0; b1370e9 already committed matched active dense and bracketed attribution tools. Preserve pre-existing unrelated dirty native/asset/UID changes. No runtime change or DLL deployment in this task.

## Recorded observations

Both runs: RTX3060Ti/i5-12400F, Godot4.7.2 GL compatibility debug, uncapped, VSync off, actual courtyard durable roster, 1000 visible, zero culled, 40 injected deaths, successful revival, 24 shots, 419-420 ticks. Same world-view rectangle and zoom values. Historical 1920x1080 vs current 2560x1440; peak bullets 340 vs 526; start/end checksums differ. Not matched causal evidence.

| Scope | Old mean ms | Recent mean ms | Ratio |
|---|---:|---:|---:|
| Frame interval | 1.9664 | 12.1775 | 6.19 |
| Battle AI per physics tick | .7814 | .7885 | 1.01 |
| Physics per tick | .8589 | .8927 | 1.04 |
| Engine6 native present per display frame | .2654 | 6.9811 | 26.30 |
| Process per display frame | .3296 | 7.1978 | 21.84 |
| Rendering server CPU | .8000 | 2.8658 | 3.58 |
| Rendering server GPU | .5621 | 1.4787 | 2.63 |
| World draw CPU | .3987 | .2883 | .72 |

508.53 -> 82.12 observed mean FPS, not a matched regression ratio. AI and physics are close; native present is the largest measured scope increase and is nested in process. Render server metrics can refer to offset frames. Do not sum these rows or infer exact causal shares. Resolution pixel count 1.778x is a confound, not sufficient evidence to explain CPU present cost. Old body batch 11 / 1000 sprites; recent body batch 11 / 1000 sprites. Old native host has no campaign_unit_fx.hpp at that revision. First relevant restoration cohort 18e8f74, then e9eb59f, c3a51db, d217bc5, 30c5170, 168f5b5, db23801, 8e1caf8, 0396aa0, 96725af. These are code-history investigation candidates, not proven regressions. Current final raw counters: 323110 arc calls / 5756857 points / 687 render frames; 86808 local-info rebuilds; 687000 pose builds. Zero general arc cache hits is consistent with disabled general cache, not proof that enabling it helps. Existing experiments rejected multiple speculative caches. b1370e9 bracketed attribution: air 177 calls/.556ms CPU marginal, info 214/.455ms, warning 30/.346ms; bodies 11/.090ms. These frozen visibility probes are not live removable cost or additive.

## Implemented

- Workbench historical-dense reads Git-pinned old evidence and explicit local raw candidate, verifies coverage, lists differences, compares per-scope times, records input SHA256 and always labels cross-version observations unmatched.
- Workbench dense --resolution 1080p/1440p adds an opt-in diagnostic resolution with observed-window validation. Existing default is unchanged.
- 20/20 Workbench Python tests pass; real historical-dense command completed; Godot headless --check-only for the scale fixture exited 0. No GUI launch, live benchmark, full gate or speculative native build in this task.

## Next gates

1. Compare same-resolution current 1080p and 1440p, repeated matched control, instrumentation separated, actual live 60Hz plus fixed trace. Explicit rendered permission needed. Historical checkout must use its own full runtime/DLL, isolated user data and caches; never use a new DLL against old GDScript or overwrite live DLL. Keep both pinned original fixtures and report changed workload, camera, frame cadence, effect counts and checksum.
2. Compare relevant feature cohorts in isolated historical runtime (first 18e8f74, then role/FX changes), using both native-only feature toggles and comparable full runtime workload. A changed gameplay trace is descriptive, not exact A/B. Profile present unit/underlay/air/info/attack time, allocations, geometry and server submission. Distinguish per-tick from per-display-frame work.
3. Target common exact geometry generation/submission and retained state for proven costly paths (air/info/warnings); preserve visibility, pixels, ordering, animation, game mechanics. No new production optimization until matched work and raster validation establish benefit. Restore the historical 500 FPS target as a diagnostic aspiration, not a guaranteed current-content acceptance floor; 1000 live P99 <=16.67ms remains open.
4. Finish existing 650 FPS campaign, full gate, scale/lifecycle and actual gameplay validation after accepted changes, then shift effort toward content. Do not rerun full gates for tool-only edits.

Evidence: engine6_evidence/ai_workbench_historical_dense_20261215.json (derived observation with input hashes), prior ENGINE6_RENDER_LIFETIME_SPATIAL_OPTIMIZATION.md and AI_WORKBENCH_DENSE_ATTRIBUTION_20261215.md. Current raw file stays in ignored diagnostic storage; no production saves or editor changed.
