# Dynamic world and native empty FX retention - 2026-12-15

Base e77fb58. Default enabled. Retain empty native projectile/underlay lists and skip unused prior packet copy. Script FX layers clear once at expiry and retain active draw cadence. Common exact background key shared with civilian depth owner when ground/shield/graves are separately retained; includes locked/open exits and rifts. Prior rejected empty-background experiment stays off. No combat, ordering, or quality changes.

2560x1440 GL Compatibility RTX 3060 Ti, uncapped VSync off. Four rotated modes, 32 ticks, 96 timed intervals/mode per scenario, same native snapshot per tick. Mode 0 reference, 1 candidate, 2 frame-only profiler, 3 detailed render profiling including history. Physics profiling excluded. P99 at n=96 is max. Live: 2s warmup + 2s measurement, durable HP, scripted input, no detailed profiler.

| Map | Ref ms | Candidate ms | Frame-only ms | Detailed ms | Live FPS | Live P99 ms |
|---|---:|---:|---:|---:|---:|---:|
| forest | 1.304 | 1.274 | 1.312 | 1.301 | 539.5 | 3.151 |
| entrance | 1.472 | 1.190 | 1.211 | 1.221 | 712.3 | 2.540 |
| village | 2.106 | 1.496 | 1.517 | 1.520 | 592.9 | 3.723 |
| gate | 1.374 | 1.350 | 1.343 | 1.312 | 547.4 | 3.418 |
| courtyard | 2.239 | 2.200 | 2.183 | 2.131 | 423.9 | 5.143 |
| hall | 2.445 | 2.397 | 2.419 | 2.385 | 287.1 | 7.666 |
| boss1 | 2.108 | 2.056 | 2.106 | 2.143 | 436.9 | 5.561 |
| boss2 | 2.008 | 2.094 | 2.051 | 2.037 | 403.1 | 6.861 |

Common dynamic callbacks 3840 -> 1104, native empty skips 1820. Civilian background entrance 160->24, village 160->32. Candidate includes transition clears after reference. Seven mean improvements, boss2 slower; forest/boss2 worst interval worsened. Hall mean ~2% better; no substantial Hall FPS recovery. Detailed profiler cost small/mixed in this render-only sample. Village prop preparation .1314ms and actor .0772ms remain; no new prop algorithm activated. All-map 500 FPS target unmet. Prior build comparison not matched.

Final GL 304 checks, 10 exact viewport pairs including active/expired Hall FX. Strict F5 native owner 179/179, F5/F10 parity 93/93. Native FX headless 850/851; knight pursuit dash afterimage assertion also fails with new empty-layer optimization off (same DLL, unchanged combat code, not a historical binary reproduction). No test weakened. Final DLL build 2bda492b9410aa27 deployed and fresh-process load verified; SHA256 0a3f5242f66d022cefa22548714795d11b01ef4cb79cd2e4130a9133e2502e86. Existing editor preserved; restart if F10 build ID differs. No export.

Evidence: performance_reports/dynamic_20261215. Reproduce using tests/engine6_dynamic_retention_profile.gd --dev-maps. Remaining: active native FX submission, physics profiler overhead and longer live repeats, village prop/actor, exact historical regression, manual and release gates.
