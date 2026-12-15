# Common performance contract and attack geometry batching - 2026-12-15

Base 083d0de / build 7a48bf503d400d41. Preserve descriptive 30s live evidence (not fixed trace) in report/engine6_evidence/engine6_live_checkpoint_083d0de.json. No gameplay, collision, interpolation, visual-quality, resolution, roster, simulation rate or FPS cap change. Final native build 7391cddb85c03fe5 SHA256 2c6bdb1386f8992e1867a78a3f77d1899846eaf0967a15f1bb2405a0b390561d fresh process verified.

## Durable performance guardrails
AGENTS.md points to PERFORMANCE_CONTRACT.md and tools/engine6_content_contract.json. Structural checker verifies canonical route and development locations, native/script role ABI, 8 registered cases across live/tail/duel/fixed-work/fixed-render runners, existing skill enums and HUD skill names, scale fixture combat roles. Static check is not runtime ownership or exhaustive skill behavior proof. Existing native map type dispatch is not rewritten. The headless local gate now checks structure and runs new scale reference comparison before historical checks. Fixed-trace mode checks both repeated trace visits, actual traces and schedule, renderer/machine/schema; old check behavior retained. Absolute 30s live target separate. Existing checkpoint passes500, fails650 on 5 cases. Python tests pass; no CI runner installed.

## Attack presentation investigation and adopted work

Candidate pooled per-projectile CanvasItems: 73-shot isolated 130/130, 10 exact pixel pairs, cycles33.36->25.12M, but actual frozen gate late frame mismatch despite A/A stability. Fully removed and archived patch. Do not revive without exact fix.

Accepted common original-canvas ordered texture runs: eliminate redundant identity transforms, batch adjacent identical AA lines without crossing texture/mage/other order. 130/130, 10 exact isolated pairs, 25,440 redundant transforms removed in 480 presents (57,120->31,680 overall), calls38,400->33,600, present cycles36.92->34.84M. Actual GPU draw calls same in isolated sample. 560/560 and24/24 frozen map pairs; rendered timing mixed, no whole-FPS claim.

Additional coarse profiling splits attacks into trace/ward and bullets, counts visible texture/mage/line/trace visits. Hall 240 native presentations: texture1448, mage1636, line0, trace0; previous 62% attack share is workload-specific. New later sample ref units204.23M, attack88.20M cycles. Rendering submission may contain server wait; not additive wall-clock components.

Accepted circle batching: Godot AA ellipse fan and feather adapted in existing MIT-noticed native/aa_stroke_batch.hpp; public reference https://raw.githubusercontent.com/godotengine/godot/master/servers/rendering/renderer_canvas_cull.cpp (64 segments, exact world coordinates, original fill/feather order). Bounded 64 circles per batch, no moving across texture/line; shared static angle basis. First C++ lambda compile failed; corrected and deployed. Separate cooldown info slot combines identical circle and original arc geometry in one packet, with invalidation on flag change. Existing local info ordering preserved. Both new paths default ON, reference toggles available.

## Matched native-only rendered samples
Same fixed snapshots and fractions, 240 instrumented presents and 360 separate rendered intervals per mode/map, three frozen active snapshots with A/A controls. Native-only render timing not whole live FPS. Each profile 560 checks,24/24 exact pairs. Isolated info circle31/31 and5/5 exact pairs, 4-6 actual calls removed. No extra draw calls for unchanged scenes. Sparse and boss inactive-mode timing noise not a universal improvement.

| Map | Mage batch frame ms ref/new | Mage batch calls ref/new | Info circle frame ms ref/new | Info circle calls ref/new |
|---|---:|---:|---:|---:|
| forest | 0.759/0.792 | 172.0/172.0 | 0.743/0.762 | 172.0/172.0 |
| entrance | 0.661/0.659 | 183.3/183.3 | 0.651/0.651 | 183.3/183.3 |
| village | 0.795/0.802 | 230.1/230.1 | 0.798/0.790 | 227.1/227.1 |
| gate | 1.019/1.024 | 260.4/260.4 | 1.041/1.000 | 260.4/245.0 |
| courtyard | 1.447/1.260 | 307.2/281.2 | 1.268/1.179 | 281.2/253.5 |
| hall | 1.770/1.660 | 361.0/345.1 | 1.652/1.565 | 345.1/311.0 |
| boss1 | 1.074/1.055 | 302.8/302.8 | 1.127/1.008 | 298.2/258.2 |
| boss2 | 1.250/1.231 | 317.3/317.3 | 1.257/1.131 | 317.3/278.7 |

Mage bullet scope Hall89.885->28.953M cycles (-67.8%), courtyard68.515->20.639M (-69.9%); total Hall334.248->260.424M. Info circle Hall277.47->255.61M total; boss1 105.6->80.36M; boss2 130.80->110.36M. Frozen active scene draw calls decrease substantially in high-unit maps; actual real-time evidence separate.

## Scale workload
30 fixed ticks, one native presentation/tick, independent unit axis (natural incidental bullets), projectile axis (50 units), mixed axis (both). All 15 cases,19740 checks, up to 1000 units and peak5023 bullets. Native standalone host has no legacy_ai_ticks bridge field: first test accessed it and failed, corrected to check actual campaign+centralized director and full ticks. Counters compare immutable reference. Not GPU/FPS or maximal collision density test. Injected projectiles may not yet contact dense armies during short window. Candidate-sample counter is sum of snapshot counters, not unique pairs.

| Units | Added projectiles | Mixed peak | Physics ms/tick | Native present ms/call (headless) | Native render commands/30 calls |
|---:|---:|---:|---:|---:|---:|
| 50 | 100 | 101 | 0.121 | 0.153 | 6872 |
| 100 | 500 | 503 | 0.201 | 0.357 | 22810 |
| 200 | 1000 | 1005 | 0.255 | 0.693 | 45674 |
| 500 | 3000 | 3012 | 0.538 | 1.768 | 130211 |
| 1000 | 5000 | 5023 | 0.860 | 3.643 | 230965 |

Raw evidence performance_reports/scalable_20261215. Next focus residual unit traversal and render server synchronization on dense maps, boss physics tail, village path spikes, actual registered capability refactor and collision-heavy/rendered scale plus repeated lifecycle checks. No arbitrary new map/role speed guarantee.

## Final live and regression verification

30s per condition, same rendering settings, actual separate live workloads. Descriptive only; not a fixed-trace causal comparison.

| Scenario | Prior FPS | New FPS | P99 ms | Max ms |
|---|---:|---:|---:|---:|
| forest | 726.3 | 761.0 | 2.161 | 4.159 |
| entrance | 953.9 | 948.2 | 1.969 | 3.855 |
| village | 699.8 | 663.6 | 4.575 | 7.252 |
| gate | 572.7 | 587.1 | 3.400 | 6.494 |
| courtyard | 543.9 | 603.7 | 3.333 | 6.412 |
| hall | 511.9 | 589.0 | 3.290 | 5.512 |
| boss1 | 585.0 | 633.6 | 4.919 | 12.220 |
| boss2 | 593.7 | 656.7 | 4.029 | 9.613 |

Arithmetic mean across 8 conditions: 648.4 -> 680.4 FPS. Absolute gate 500: 8/8; 650: 4/8 (gate, courtyard, hall, boss1 below). All legacy=0. Native route 179/179; practice parity 93/93. Second scale run 19740/19740, 15/15 exact checksum and operation-counter comparisons passed immutable v1 reference. Python performance checker 17/17, fixed-trace runner 6/6, local gate helper 3/3.

Actual new-schema fixed trace: 48/48 fixture checks, 16 rows. Strict comparator rejected boss1 and boss2 workload mismatch between visits, even comparing the same file to itself. Six normal scenario traces matched; no complete new fixed-trace baseline promoted. Boss manual-tick MultiMesh interpolation warnings remain. Full historical integrated gate, dense collision/real-GPU scale, extended lifecycle/leak, historical knight/HUD issues and runtime capability registry are not completed. No thresholds relaxed. Raw final evidence: performance_reports/scalable_20261215/extended.json, fixed_trace.json, scale_repeat.json.
