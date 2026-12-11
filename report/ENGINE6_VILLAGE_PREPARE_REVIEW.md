# Village civilian and scenery preparation candidate review
Base 55e429a. Normal development mode, serial quiet isolated GL Compatibility (RTX 3060 Ti, 2560x1440). Previous ordinary Village A CPU scopes per frame: actor prepare .118416 ms, prop prepare .134087, background .033253, actor draw .005167, prop draw .010846; entrance actor .055317, prop .050618. Prioritize preparation rather than removing authored visual elements.

## Candidates (all remain OFF)
- Layout reuse: retain per-actor slice membership and player slice; when membership/death changes, rebuild original roster order and occupied slices, otherwise retain node order. Position, visibility, pose keys and player packet still update. Candidate assumes authored roster remains fixed within stage, as current retained owner setup does; no dynamic spawn/reorder guarantee. Lazy arrays released on stage clear. Reference actor path retained inline; candidate helper uses same pose fields. Existing depth state tests exercise death, half-open boundary, motion and view changes.
- Native static occlusion: one mixed batch resolves static axis-aligned default-sample descriptors directly via original four offsets, strict depth/Rect2/alpha threshold and original Image pixels. Returns Vector2i target/forced-outline flags for static slots, ordered broadphase candidate arrays for dynamic slots. Existing fade/contact alpha, culling, static runs, dynamic prop effects, footprint outlines unchanged. Only small-roster batch path (<96 occluders) when descriptors enabled, not exact candidate cache or dense spatial grid. No general rotation/layer/alternate sample support. Static descriptor triples allocated lazily, stage scoped. 5400/5400 direct checks with floating alpha threshold boundaries, mixed static/dynamic, empty points and view masks, negative coordinates, endpoints, different source sizes.
- Compact pose: for non-dynamic pose key combine direction/moving/walk phases/hit flash flags with job/appearance/state in Vector4i, retain exact scalar hit radius; existing dynamic melee/notice/work keys unchanged. Only existing actor preparation path; no combination with layout candidate. Uses current bounded authored enum/variant values. Diagnostic only.
- First timing harness failed to collect profiler scopes because initial 2s warmup not bypassed; corrected offset and checked exactly one scope sample per frame. Initial pixel results not used for performance acceptance. Atlas fixture initially invoked headless (exit2); rerun with renderer passed.
- Fixed fade delta override for paired fixture only (default -1 uses original process delta). During matched render measurements fade delta=0 to avoid first/second-mode unequal alpha progression; actual fade state correctness separately tested with .037 delta. No production clock or scheduling change. Thus paired FPS is render replay, not full real-time gameplay FPS, and fade workload not representative of every situation.

## Active paired results
240 physical ticks, first30 excluded; 4 measured render fractions/tick, 840 intervals/mode, alternating mode order, same native checksum/clock/bullet count within pair. Moving actor samples nonzero. Pixel fixture 5 scenarios each entrance/village, 10 combined layout+occlusion cases exact max channel0, 10 compact pose cases max0, with overlapping and boundary/dead actors. Controlled mirror modifications only in pixel fixture.
| Candidate/map | FPS off -> on | Target scope ms off -> on |
|---|---:|---:|
| layout village | 674.83 -> 662.51 | actor .11985 -> .12672 |
| layout entrance | 901.79 -> 898.86 | actor .05687 -> .05600 |
| occlusion village trial1 | 723.77 -> 731.10 | prop .12758 -> .12330 |
| occlusion entrance trial1 | 905.97 -> 907.64 | prop .05066 -> .04352 |
| both village | 728.54 -> 721.85 | actor .11163 -> .11861, prop .12622 -> .12583 |
| both entrance | 919.75 -> 925.77 | actor .05501 -> .05541, prop .04978 -> .04327 |
| occlusion village trial2 | 736.70 -> 732.05 | prop .12662 -> .12489 |
| occlusion entrance trial2 | 902.50 -> 889.05 | prop .05090 -> .04485 |
| compact pose village | 708.96 -> 710.68 | actor .11636 -> .11522 |
| compact pose entrance | 902.37 -> 907.97 | actor .05684 -> .05732 |
Layout reuse 826/840 village,839/840 entrance in first isolated test, yet target CPU did not improve in village. Native occlusion prop preparation improves consistently in both maps, but entrance P99 increased 1.899->2.128 and 1.964->2.168 (both >10%), whole frame gains inconsistent. Compact key no meaningful consistent target scope gain. All three default disabled rather than accept unproven benefit; no active new performance win claimed. No new cache allocations until explicit candidate use; default code retains small diagnostic branch checks. Preserve candidate measurements and reference for further research.
Final functional: native static5400, default depth9324, combined candidate9326, atlas lifetime11 (same 67108860-byte release), campaign96 pass. No attack/AI/collision/graphics rule change. No package export or stress.

## Next
Avoid additional tiny key/cache variants without larger cost evidence. Profile actual retained body/ring canvas traversal and static scenery submission, consider ordered native actor packet preparation with exact pose inputs and no scene-order changes; compare draw calls and actual CPU/GPU. Then shared forest cost, resource/transition, dependency/arena modularization, content registry, large battle scaling and final800 FPS.
Evidence: report/engine6_evidence/engine6_village_prepare_review.json

## Final ordinary active validation
| Map | Previous FPS | Current FPS | P99 ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 671.00 | 699.61 | 2.595 | 0 |
| entrance | 870.91 | 883.09 | 1.890 | 2 |
| village | 602.03 | 667.41 | 3.442 | 2 |
| gate | 803.81 | 890.26 | 1.795 | 9 |
| courtyard | 819.05 | 855.91 | 2.233 | 16 |
| hall | 906.60 | 902.00 | 2.062 | 13 |
| boss1 | 701.01 | 663.23 | 3.440 | 109 |
| boss2 | 699.55 | 696.32 | 3.269 | 1061 |

1385/1385 rendered checks, 8/8 scenarios complete, mean 782.23 FPS, 4/8 >=800, no measured frame >16.67ms. All three candidates OFF. Do not attribute cross-run FPS changes to disabled candidates. Boss2 workload 1061 peak vs 82 previous; gate issues: ["boss1: workload mismatch; review or rerun", "boss1: mean_ms regression 5.7%", "boss1: below 800 FPS", "boss2: workload mismatch; review or rerun", "boss2: below 800 FPS", "entrance: workload mismatch; review or rerun", "forest: below 800 FPS", "hall: workload mismatch; review or rerun", "village: workload mismatch; review or rerun", "village: below 800 FPS"]. Both exact route-detail and canonical render gates pass with existing baselines. No full target certification.
