# Engine 6 ordered GPU information instancing (2026-12-15)

Parent 16dbe86. Final native build 12f035b283275ced, SHA256 2cdbfdfc46fd1ce6992583763c3685f3642adc27c4c0922843613ad4000188fa. Candidate and installed fresh-process probes pass. Existing unrelated header timestamp/atlas/UID work retained.

## Production implementation

Native info_gpu_batch.hpp retains exact CPU tessellation and roster order, with one MultiMesh/vertex shader fetching unquantized RGBAF geometry rows. The style hash uses exact visible HP, danger, cooldown and hit offset. The mesh contains the original seven HP rectangle slots, 196 circle vertices, exact AA grey outline, open/closed dynamic arc and expiry pulse topology; inactive ranges degenerate. No gameplay/animation/color/quality change. Compact rows contain rect bounds/colors and dynamic arc XY/alpha; separate exact background rows keyed by hit offset. Identity of the immutable style sequence controls upload reuse, positions are instance transforms. Resource ownership is native, cleared before RID release. Work counters include actual geometry texture uploads and instance-buffer submissions; GPU calls measured separately.

Shared campaign setup selects GL Compatibility rendered policy: enter at previous visible body count >=1000, exit <800; headless/other backends retain old path. Explicit diagnostic override. Bound unique styles <=2048 (not total roster); over-limit or checked submission failure restores original per-slot rendering in the same frame and disables GPU path until next stage. No map-specific policy, F5/F10 use same setup. Actual fallback cap failure not forced in raster tests. Other adapters/platforms/long sessions not certified.

## Measured A/B, 1000 active all-visible fixed ticks

420 ticks per visit, ABBA exact trace, 120 warmup, 300 samples/visit, same native revision per comparison, 2560x1440. Frame scope is one presentation per fixed tick, not actual live FPS. Environment clock and repeat variance preserved.

| Candidate | Reference mean ms | Candidate mean ms | P99 ref/new ms | Calls ref/new |
|---|---:|---:|---:|---:|
| Full geometry rows (v1) | 12.342 | 10.986 | 16.241/15.069 | 719.49/509.80 |
| Compact rows | 12.254 | 9.172 | 15.845/12.771 | 719.49/509.81 |
| Final production-safe build | 13.163 | 9.703 | 16.788/14.213 | 719.50/509.81 |

Final -26.28% mean, -15.34% P99, -21.33% RS CPU, -12.06% RS GPU, -29.14% calls. Final repeat spread A5.89%, B11.36%; second compact run A1.11%, B1.74%. No exact causal live FPS ratio. Full geometry cumulative 1689927680 bytes -> compact 237154304 bytes (85.97% reduction) per 421 presents, of which 40570880 bytes background; 94168 style builds, 217 final styles. Warm fixed ticks change styles every tick; no hits in this fixture. Actual live may reuse across renders. Future improve dynamic arc generation and background hit-offset storage. First full-rows implementation retained in raw folder, superseded.

## Raster and functionality

Initial/compact small 52/52, five exact raster snapshots. Compact isolated map test 560/560 across 8 authored conditions and dense500/1000, 60 exact reference/candidate comparisons, forest zero units valid. Final small test 90/90, nine exact samples incl HP, danger, mixed cooldown, culling/reappearance, zoom; initial extra damage test's danger-coverage assertion failed (enemy fixture produced 2 HP bars, 0 danger, 28 cooldowns); retained failure, added actual existing two-hit ally danger fixture, pass. Final large fixture 186/186, 12 exact candidate rasters, all 2000/5000 bodies visible and GPU frames proven. 2000 calls 682->300, 624->248, 765->376; 5000 calls 1691->750, 1581->647, 1806->872. Large test fixed snapshots only, no 5000 live FPS or long-session memory claim. Quick headless 20892 checks (19740 scale, 179 owner, 121 F5/F10, 852 unit FX), content registry pass, tool tests 21/21. Existing pinned references retained. Final full headless gate 42/42, 83695 checks, 141.128s, current work and scale reference pass; no reference rebaseline. Full gate does not certify rendered FPS.

## Actual live dense production path

2560x1440, 2s warmup/5s measured, 1000 all-visible durable combat, revival, 419 ticks, GPU frames996, no fallback. Mean 115.393 FPS, P99 15.556ms, max17.776ms. Previous unmatched 82.119 FPS/P99 19.779ms. Observed improvement 40.5%, not a matched causal percentage. Live P99 <=16.67 met in this sample, max still >16.67. 500 FPS historical aspiration remains open.

## Next

Extend common ordered GPU geometry submission to live FX/air/warnings, then projectile circles/traces; do not reorder translucent effects or reduce detail. Retain actual geometry and prove raster parity and real gains. Then full 2000/5000 live, mixed projectile load, lifecycle/memory, all-map live30/650 and manual gameplay acceptance. Current normal-map policy unchanged (<1000); no new ordinary-map FPS certification. Evidence report/engine6_evidence/gpu_info_batch_20261215.json, raw Workbench folders and quiet logs.
