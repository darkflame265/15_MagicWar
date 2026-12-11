# Ordered sparse projectile grid traversal
Base 6288afb. One low-priority single-job native build and bounded serial low-priority headless tests. No FPS, GPU rendering, timing measurement, stress, export, game detection or background tasks. Default enabled in common BulletSimulation; separate IndependentBattleHost unchanged.

## Implementation
80 uint64 row occupancy masks (640 bytes per simulation, plus flag/counters). Reset masks at actual grid rebuild; set one bit on first insert into empty team cell. Both touched/full-clear modes supported; no stale mask on next rebuild even after direct mode, clear or diagnostic toggle. Multi-column queries AND the row mask with inclusive x range, enumerate lowest set bit using MSVC x64 intrinsic or GCC/Clang builtin, clear that bit. No shift by 64 (60 columns); never call bit scan on zero. Original y/x order and per-cell body insertion order preserved, strict first-contact tie rule unchanged. Single-column query retains dense scan. No changes to narrowphase, damage, wall eligibility, AI or visuals. No per-tick mask allocation. Threshold width >1 is a chosen heuristic, not timed crossover; extra mask maintenance/branch costs and dense/small workload tradeoffs unmeasured. Counters compiled out in ordinary uncounted variant.

## Operation evidence
| Metric | Boss 1 old | Boss 1 new | Boss 2 old | Boss 2 new |
|---|---:|---:|---:|---:|
| Grid cell visits | 722956 | 20372 | 1032906 | 47733 |
| Row mask queries | 0 | 246476 | 0 | 351071 |
| Mask resets | 0 | 19200 | 0 | 19200 |
| Mask writes | 0 | 8111 | 0 | 9524 |
| Simple sum | 722956 | 294159 | 1032906 | 427528 |

240 ticks after warmup. Cell visits down 97.18/95.38%; simple event sum down 59.31/58.61%. These are unlike-cost events and not CPU instructions, timing or total FPS. Bit scanning and range calculation not individually counted. All other previous collision counters, map trace, native render digests unchanged. Existing wall filter and touched clear retained. Independent fixture 26440 -> 5658 visits, 1760 row queries, 2880 resets,1056 writes. 488 checks pass: duplicate/tied body positions, moving/reordered/team-changing rosters, sparse/dense rows, large inclusive queries reaching edge columns, stationary bullets, direct/nonmixed/empty-no-bullet cases, clear, toggle both policies. Exact full recorded collision outputs across modes, expected first body on tie. Initial parse error from required spawn kind omitted, corrected.

## Verification
Historical touched baseline preserved; zero-extend schema with three counters only, dense traversal reproduces old reference. New reviewed compare_sparse permits only traversal/mask metrics, validates coverage and rejects increased simple event count or unrelated changes. Separate canonical baseline; 4 whole-map probes (legacy,candidate,2 independent canonical forward/reverse), 180+242 checks each, exact previous map/visual outputs; zero final issues. Python gate 14/14. Uninstrumented map gate 2x180/180, operation gate 2x82/82 unchanged. Boss contact 123/123, native operation 124/124, wall filter 243/243, touched grid 609/609, shield area 13 pass lines, campaign 503/503. No final failed tests. Rebuilt DLL committed with source; previous package unchanged. Unrelated edits preserved. Not a full stress/active FPS or pixel gate.

## Next
1. Village A total route work: graph revalidation, static link misses, footprint tests; deterministic budget/fairness and active movement coverage. Profile actual inner work before changing algorithms.
2. Boss ordered AA geometry/command retention, shared village NPC/prop rendering and forest depth. Consider further sparse traversal or eligible-wall indexing only if evidence warrants, avoid endless micro-optimizations without timing.
3. Memory/resource transition, registry/dependency/modularization, then authorized integrated rendered parity, stress, package and 800 FPS gate.

Previous baseline: report/engine6_evidence/engine6_native_touched_grid_baseline.json
Current baseline: report/engine6_evidence/engine6_native_sparse_grid_baseline.json
Evidence: report/engine6_evidence/engine6_sparse_grid_validation.json
