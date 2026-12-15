# AA stroke batching and whole-campaign validation - 2026-12-15

Base 8c18354. Preserve the current gameplay, unit AI, collision, authoring, colors, AA feather, and draw order. No frame-rate cap, resolution reduction, or omitted entities. The Godot AA polyline tessellation is adapted in the script/native helpers with MIT notices (renderer_canvas_cull.cpp, https://github.com/godotengine/godot/blob/master/servers/rendering/renderer_canvas_cull.cpp). Native final build d818113edd45f83f freshly deployed and loaded; SHA256 51e8d93199fa8de43bb8cc26fea1d1d6d78e75250cd8d9719d210a311fa578bd.

## Accepted default paths

- StageExitZone: preserve the ordered core/left/right strips of each authored shadow and main stroke in one indexed triangle array. Exact cache by passage region, shift, ink and alpha, maximum eight entries. Fill, labels, progress marker and portal unchanged. Closed 130x500 passage 150 -> 1 actual canvas draw calls. Opening/open/enter-react 151/153/154 -> 2/4/5; 5/5 exact viewport pixel pairs including fractional offset and zoom.
- Native local unit info: combine cooldown background/progress arc strips after the original circle (and expiry pulse arc); retain local per-slot ownership and style invalidation. Original ordered arc inputs preserved. Actual mage/warrior fixture 31/31, 5 exact pixel pairs, calls 26->22, 48->33, 40->25 (three states including zoom); simulation checksum unchanged. Reference switch set_info_stroke_batch(false).
- Lord sigil: batch two arcs; submit original straight spoke lines consecutively and batch only the disjoint diamonds (radius >=32, otherwise original ordering). Full sigil 30->3, including boss spiral cue usage and retained ring parts. Three exact pixel pairs. Non-sigil beam/wall warning strokes, other effects and entry-safe boundary unchanged. GDScript scalar arc math rounded to Godot float32 boundaries. Rejected full line-to-triangle conversion (30->1 but 1-6 changed channels, max 1) and initial double-precision angles (up to 6 changed channels, max 1); removed rejected implementations. Combined standalone test 16/16.

## Matched whole-frame results

2560x1440 GL Compatibility RTX3060Ti, uncapped VSync off, detailed profiler off. 72 native physics ticks per scenario, 216 timed presentations/mode, alternating order, same simulation checksum and interpolation. Force command invalidation on mode transition only; 8/8 sampled complete viewport images byte-identical. 592/592 checks in recorded run plus eight separately logged exact images; the test now explicitly asserts those images too. Fixed render interval is not actual real-time FPS.

| Map | Draw calls ref/new | Mean ms ref/new | P99 ms ref/new | Render CPU ms ref/new | Peak bullets |
|---|---:|---:|---:|---:|---:|
| forest | 245.0/192.0 | 1.251/1.226 | 2.826/3.977 | 0.612/0.623 | 0 |
| entrance | 270.0/205.0 | 1.111/0.973 | 1.765/1.283 | 0.607/0.607 | 2 |
| village | 320.3/255.3 | 1.446/1.323 | 2.326/2.831 | 0.754/0.773 | 2 |
| gate | 303.6/257.2 | 1.419/1.292 | 2.473/2.112 | 0.736/0.748 | 8 |
| courtyard | 564.5/446.5 | 2.196/1.903 | 3.698/3.083 | 1.307/1.296 | 5 |
| hall | 536.8/355.6 | 1.970/1.578 | 2.841/2.713 | 1.170/1.158 | 21 |
| boss1 | 523.2/340.2 | 2.017/1.690 | 3.119/2.941 | 1.213/1.200 | 537 |
| boss2 | 407.1/310.3 | 2.055/1.762 | 3.275/2.784 | 1.130/1.207 | 424 |

Mean interval improved in all eight, draw calls reduced in all eight. Forest and village P99 worsened; render CPU/GPU sub-scopes mixed. No claim of universal tail improvement or exact causal improvement in separate realtime runs.

## Final realtime fixture

2s warmup + 6s measure per scenario, scripted inputs, durable HP, ordinary time accumulator, detail profiling off. 17/17 coverage, zero legacy ticks. 7/8 scenarios average >=500 FPS; Hall remains below target. Boss1 workload differs from prior run (498 versus 45 peak bullets). This is a short scripted sample, not long-duration stability certification.

| Map | Mean FPS | P99 ms | Max ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 632.9 | 2.922 | 4.108 | 0 |
| entrance | 897.3 | 2.098 | 3.465 | 2 |
| village | 659.0 | 4.070 | 6.262 | 2 |
| gate | 580.5 | 3.440 | 7.132 | 7 |
| courtyard | 562.0 | 3.160 | 4.474 | 14 |
| hall | 424.6 | 4.471 | 6.104 | 27 |
| boss1 | 587.9 | 4.792 | 13.785 | 498 |
| boss2 | 554.0 | 5.063 | 7.972 | 741 |

## Verification and remaining
Stage exit behavior 322/322, strict native route 179/179 across 7 maps, campaign/practice parity 93/93. No user save, editor or unrelated files changed. Earlier common-HUD policy and knight afterimage failures not rechecked/fixed; no full release gate or export. Remaining: Hall residual active unit info/overlay and root draw attribution, targeted exact batches only when measured, longer repeated matched live run. Existing beam/wall cue and entry-safe outline unchanged.

Raw logs/JSON in performance_reports/stroke_batch_20261215. Reproduction tests: engine6_stroke_batch_test.gd, engine6_info_stroke_test.gd, engine6_stroke_batch_profile.gd; live engine6_dynamic_retention_profile.gd --dev-maps --live-only --long-live.
