# Touched-cell projectile collision grid
Base fe4c099. Operation-first policy: one low-priority single-job template_release build, serial bounded low-priority headless tests. No GPU rendering, FPS/timing, process detection, stress, export or background tasks. Default enabled in common BulletSimulation, IndependentBattleHost pipeline unchanged.

## Implementation
Original 60x40x2 team grid keeps its vectors and original row/column scan and body insertion order. On first insertion into an empty cell, record its index in a bounded fixed array, exactly once per occupied team cell. At next grid rebuild clear only those cells, then reset count and append current bodies. No per-tick touched-list allocation. Additional storage 4800 ints (19200 bytes on this Windows build) plus count/flag and diagnostic counters, not total memory measurement. Direct-mode ticks and clear() retain pending indices until next actual grid rebuild (no grid lookup in valid two-body direct mode); diagnostic mode switch clears full grid and resets pending indices outside advance counters. Existing input assumptions retained: empty roster tested only with no bullets; invalid roster/team inputs not generalized. Original full-clear mode retained via set_touched_grid(false). No change to contact math, wall filtering, grid cell traversal, damage, AI or visuals. Counters default off, added checks still execute during normal grid inserts; CPU timing not measured.

## Operation evidence
| Metric | Boss 1 old | Boss 1 new | Boss 2 old | Boss 2 new |
|---|---:|---:|---:|---:|
| Grid clears | 1152000 | 8120 | 1152000 | 9538 |
| Grid inserts | 18960 | 18960 | 18960 | 18960 |
| Occupancy checks | 0 | 18960 | 0 | 18960 |
| Index records | 0 | 8111 | 0 | 9524 |
| Cell visits during query | 722956 | 722956 | 1032906 | 1032906 |

240 measured native ticks per scenario, after warmup. Clears reduce 99.30/99.17%; first clear uses previous warmup occupancy, so clear/record counts need not match. Clear + occupancy check + index record simple sum 35191/38022 vs 1152000 (96.95/96.70% fewer counted events; unlike operation costs not equivalent). No claim of total CPU/FPS gain. All other 24 previous collision metrics and existing map trace/visual digests match, including wall optimization. Independent 48-tick fixture clears 153600 -> 338, 456 checks, 352 records; exact damage/impact/remaining bullet buffers across old/new/mode-switch. All 606 checks pass (including each tick occupancy, mode transitions, duplicate cell, reordered/moved/team-switched bodies, clamped edge cells, reset). First test parse failed from omitted required body_radii argument; corrected.

## Verification
- Historical wall-filter baseline unchanged; extend old schema with two zero counters only to compare full-clear reference. Reference run reproduces exactly. Candidate A/B and two independent forward/reverse canonical runs each 180+242 checks; exact old map state and native render hash, unchanged unrelated counters. New separate baseline; explicit compare_grid rejects unrelated changes and missing coverage or increased aggregate bookkeeping. 12 Python checks pass; canonical native gate zero issues.
- Existing uninstrumented map gate 2x180/180, operation gate 2x82/82 zero issues. Boss contact 123/123, native operation 115/115, wall filter 240/240, shield area 13 pass lines, campaign 503/503. All final tests passed. Prior package unchanged; new DLL and source together. No actual rendered parity or FPS target certification. Existing unrelated local edits preserved.

## Next priority
1. Sparse grid traversal: measure empty vs occupied cells and evaluate row occupancy bitmasks or ordered occupied ranges, preserving ascending y/x and original body order. Compare bookkeeping including dense/empty and large query cases; 722956/1032906 query cell visits remain. Use same grid for all BulletSimulation scenarios.
2. Village route graph/cache/footprint costs and fixed budget fairness; then boss ordered AA geometry, shared village NPC/prop depth and forest, resource lifetime/transition, registry/dependency cleanup.
3. Final authorized rendered parity, active all-map 800 FPS, stress and package checks remain separate.

Previous baseline: report/engine6_evidence/engine6_native_wall_filter_baseline.json
Current baseline: report/engine6_evidence/engine6_native_touched_grid_baseline.json
Evidence: report/engine6_evidence/engine6_touched_grid_validation.json
